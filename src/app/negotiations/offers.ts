import { Icon } from '../core/icons/icon';
import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { HubConnection, HubConnectionBuilder, HttpTransportType } from '@microsoft/signalr';
import { forkJoin, Observable, Subject, switchMap, catchError, EMPTY, tap } from 'rxjs';
import { AuthService } from '../core/auth/auth.service';
import { NegotiationApi, Offer, OfferMessage } from '../core/bookings/negotiation-api';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { CheckoutActions } from '../payments/checkout-actions/checkout-actions';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [CurrencyPipe, RouterLink, TranslatePipe, CheckoutActions, Skeleton, Icon],
  templateUrl: './offers.html',
  styleUrls: ['./offers.css', '../shared/guest-collection.css'],
})
export class Offers {
  private readonly api = inject(NegotiationApi);
  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly destroy = inject(DestroyRef);
  private readonly refresh = new Subject<void>();
  private connection?: HubConnection;
  private timer?: ReturnType<typeof setInterval>;
  protected readonly i18n = inject(I18nService);
  protected readonly id = inject(ActivatedRoute).snapshot.paramMap.get('id');
  protected readonly offers = signal<Offer[]>([]);
  protected readonly offer = signal<Offer | null>(null);
  protected readonly messages = signal<OfferMessage[]>([]);
  protected readonly older = signal(false);
  protected readonly offset = signal(0);
  protected readonly fetching = signal(true);
  protected readonly busy = signal(false);
  protected readonly failure = signal('');
  private history: OfferMessage[] = [];

  constructor() {
    this.refresh.pipe(switchMap(() => this.read()), takeUntilDestroyed(this.destroy)).subscribe();
    afterNextRender(() => {
      this.load();
      this.timer = setInterval(() => this.load(), 15_000);
      void this.connect();
    });
    this.destroy.onDestroy(() => {
      clearInterval(this.timer);
      void this.connection?.stop();
    });
  }

  protected load(): void { this.refresh.next(); }

  protected page(offset: number): void {
    this.offset.set(offset);
    this.load();
  }

  protected respond(action: string, subtotal?: string): void {
    const offer = this.offer();
    if (!offer || this.busy()) return;
    this.busy.set(true);
    this.failure.set('');
    this.api.respond(offer, action, subtotal === undefined ? undefined : Number(subtotal))
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: updated => { this.offer.set(updated); this.busy.set(false); this.load(); },
        error: () => { this.failure.set('offers.actionError'); this.busy.set(false); this.load(); },
      });
  }

  protected proceedToPayment(): void {
    const offer = this.offer();
    if (!offer || this.busy()) return;
    this.busy.set(true);
    this.failure.set('');
    this.api.proceedToPayment(offer.id).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: updated => {
        this.offer.set(updated);
        this.busy.set(false);
        if (updated.bookingId) void this.router.navigate(['/checkout/stays', updated.bookingId]);
      },
      error: () => { this.failure.set('offers.actionError'); this.busy.set(false); this.load(); },
    });
  }

  protected send(event: SubmitEvent): void {
    event.preventDefault();
    const id = this.id;
    if (!id || this.busy()) return;
    const form = event.currentTarget as HTMLFormElement;
    const text = String(new FormData(form).get('message') ?? '').trim();
    if (!text) return;
    this.busy.set(true);
    this.failure.set('');
    this.api.send(id, text).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { form.reset(); this.busy.set(false); this.load(); },
      error: () => { this.failure.set('offers.actionError'); this.busy.set(false); },
    });
  }

  protected loadOlder(): void {
    const before = this.messages()[0]?.id;
    if (!this.id || before === undefined || this.busy()) return;
    this.busy.set(true);
    this.api.messages(this.id, before).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.history = [...rows, ...this.messages()];
        this.messages.set(this.history);
        this.older.set(rows.length === 50);
        this.busy.set(false);
      },
      error: () => { this.failure.set('offers.actionError'); this.busy.set(false); },
    });
  }

  private read() {
    const request: Observable<unknown> = this.id
      ? forkJoin({ offer: this.api.get(this.id), messages: this.api.messages(this.id) }).pipe(tap(value => {
        this.offer.set(value.offer);
        const earliest = value.messages[0]?.id;
        const combined = [...this.history.filter(row => earliest === undefined || row.id < earliest), ...value.messages];
        this.messages.set(combined);
        if (!this.history.length) this.older.set(value.messages.length === 50);
      }))
      : this.api.list(this.offset()).pipe(tap(offers => this.offers.set(offers)));
    return request.pipe(
      tap(() => { this.fetching.set(false); if (this.failure() === 'offers.loadError') this.failure.set(''); }),
      catchError(() => { this.fetching.set(false); this.failure.set('offers.loadError'); return EMPTY; }),
    );
  }

  private async connect(): Promise<void> {
    const connection = new HubConnectionBuilder().withUrl('/api/v1/negotiations/live', {
      transport: HttpTransportType.LongPolling,
      accessTokenFactory: async () => {
        const user = this.auth.user();
        if (user && Date.parse(user.accessTokenExpiresAtUtc) - Date.now() < 30_000)
          await this.auth.refreshSession();
        return this.auth.accessToken() ?? '';
      },
    }).withAutomaticReconnect().build();
    this.connection = connection;
    connection.on('OfferChanged', (id: string) => { if (!this.id || this.id === id) this.load(); });
    connection.onreconnected(() => this.load());
    try { await connection.start(); this.load(); }
    catch { /* The inbox refresh timer continues when SignalR cannot connect. */ }
  }
}
