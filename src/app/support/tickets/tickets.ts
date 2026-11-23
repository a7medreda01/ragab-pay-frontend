import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe, DOCUMENT } from '@angular/common';
import { HttpClient, HttpParams } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, ElementRef, Injector, inject, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { HubConnection, HubConnectionBuilder, HttpTransportType } from '@microsoft/signalr';
import { catchError, EMPTY, forkJoin, Observable, Subject, switchMap, tap } from 'rxjs';
import { AuthService } from '../../core/auth/auth.service';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';

interface Ticket {
  id: string; subject: string; category: string; status: 'Open' | 'Resolved'; bookingId: string | null;
  assigned: boolean; assignedToCaller: boolean; dispute: Dispute | null;
}
interface Dispute { claimedAmount: number; reason: string; awardedAmount: number | null; decisionNote: string | null; response: string | null; settlementRecordedAt: string | null; }
interface Evidence { id: string; fileName: string; }
interface Message { id: number; text: string; kind: string; staff: boolean; mine: boolean; sentAt: string; }

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton, Icon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './tickets.html',
  styleUrls: ['../../admin/operations.css', './tickets.css'],
})
export class Tickets {
  private readonly http = inject(HttpClient);
  private readonly auth = inject(AuthService);
  private readonly document = inject(DOCUMENT);
  private readonly destroy = inject(DestroyRef);
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);
  private readonly injector = inject(Injector);
  private readonly log = viewChild<ElementRef<HTMLOListElement>>('messageLog');
  private readonly refresh = new Subject<void>();
  private hub?: HubConnection;
  private timer?: ReturnType<typeof setInterval>;
  protected readonly staff = this.route.snapshot.data['staff'] === true;
  private readonly api = '/api/v1/support/' + (this.staff ? 'desk' : 'tickets');
  protected readonly path = this.staff ? '/support/desk' : '/support';
  protected readonly i18n = inject(I18nService);
  protected readonly categories = ['General', 'Booking', 'Dispute', 'Payment'];
  protected readonly tickets = signal<Ticket[]>([]);
  protected readonly ticket = signal<Ticket | null>(null);
  protected readonly messages = signal<Message[]>([]);
  protected readonly attachments = signal<Evidence[]>([]);
  protected readonly selectedFile = signal<File | null>(null);
  protected readonly attachmentError = signal('');
  protected readonly id = signal<string | null>(null);
  protected readonly booking = signal<string | null>(null);
  protected readonly category = signal('General');
  protected readonly status = signal<'Open' | 'Resolved' | ''>(this.staff ? 'Open' : '');
  protected readonly offset = signal(0);
  protected readonly more = signal(false);
  protected readonly older = signal(false);
  protected readonly fetching = signal(true);
  protected readonly loadError = signal(false);
  protected readonly busy = signal(false);
  protected readonly actionError = signal(false);
  private history: Message[] = [];
  private loadedHistory = false;

  constructor() {
    this.refresh.pipe(switchMap(() => this.read()), takeUntilDestroyed(this.destroy)).subscribe();
    afterNextRender(() => {
      this.route.queryParamMap.pipe(takeUntilDestroyed(this.destroy)).subscribe(query => {
        this.id.set(query.get('ticket'));
        this.booking.set(query.get('bookingId'));
        this.category.set(this.booking() ? 'Booking' : 'General');
        this.ticket.set(null);
        this.messages.set([]);
        this.attachments.set([]);
        this.selectedFile.set(null);
        this.attachmentError.set('');
        this.history = [];
        this.loadedHistory = false;
        this.actionError.set(false);
        this.page(0);
      });
      this.timer = setInterval(() => this.load(), 15_000);
      void this.connect();
    });
    this.destroy.onDestroy(() => {
      clearInterval(this.timer);
      void this.hub?.stop();
    });
  }

  protected filter(status: string): void {
    if (status !== '' && status !== 'Open' && status !== 'Resolved') return;
    this.status.set(status);
    this.page(0);
  }

  protected page(offset: number): void { this.offset.set(offset); this.fetching.set(true); this.load(); }
  protected load(): void { this.refresh.next(); }

  protected create(event: SubmitEvent): void {
    event.preventDefault();
    if (this.staff || this.busy()) return;
    const form = event.currentTarget as HTMLFormElement;
    const values = new FormData(form);
    const request = {
      subject: String(values.get('subject')).trim(),
      category: this.category(),
      bookingId: String(values.get('booking') ?? '').trim() || null,
      message: String(values.get('message')).trim(),
    };
    this.save(this.http.post<Ticket>(this.api, request), ticket => {
      form.reset();
      void this.router.navigate([this.path], { queryParams: { ticket: ticket.id } });
    });
  }

  protected reply(event: SubmitEvent): void {
    event.preventDefault();
    const id = this.id();
    if (!id || this.busy()) return;
    const form = event.currentTarget as HTMLFormElement;
    const text = String(new FormData(form).get('reply') ?? '').trim();
    if (!text) return;
    this.save(this.http.post(this.detailUrl(id) + '/messages', { text }), () => { form.reset(); this.load(); });
  }

  protected setStatus(ticket: Ticket): void {
    const status = ticket.status === 'Open' ? 'Resolved' : 'Open';
    this.save(this.http.put<Ticket>(this.detailUrl(ticket.id) + '/status', { status }), () => this.load());
  }

  protected administer(): boolean { return this.staff && this.auth.hasRole('Admin'); }

  protected assign(ticket: Ticket): void {
    const url = this.detailUrl(ticket.id) + '/assignment';
    this.save(ticket.assigned ? this.http.delete<Ticket>(url) : this.http.post<Ticket>(url, {}), () => this.load());
  }

  protected fileClaim(event: SubmitEvent, item: Ticket): void {
    event.preventDefault();
    const data = new FormData(event.currentTarget as HTMLFormElement);
    this.save(this.http.post<Ticket>(this.detailUrl(item.id) + '/dispute', {
      amount: Number(data.get('amount')), reason: String(data.get('reason') ?? ''),
    }), () => this.load());
  }

  protected decide(event: SubmitEvent, item: Ticket): void {
    event.preventDefault();
    const data = new FormData(event.currentTarget as HTMLFormElement);
    this.save(this.http.post<Ticket>(this.detailUrl(item.id) + '/dispute/decision', {
      amount: Number(data.get('amount')), note: String(data.get('note') ?? ''),
    }), () => this.load());
  }

  protected upload(event: SubmitEvent, item: Ticket): void {
    event.preventDefault();
    const form = event.currentTarget as HTMLFormElement;
    const data = new FormData(form);
    if (!this.selectedFile() || this.id() !== item.id) return;
    this.save(this.http.post(this.detailUrl(item.id) + '/attachments', data), () => {
      form.reset();
      if (this.id() === item.id) this.selectedFile.set(null);
      this.load();
    });
  }

  protected chooseAttachment(input: HTMLInputElement): void {
    const file = input.files?.[0];
    this.attachmentError.set('');
    this.selectedFile.set(null);
    if (!file) return;
    const supported = file.type ? ['image/jpeg', 'image/png', 'application/pdf'].includes(file.type)
      : /\.(jpe?g|png|pdf)$/i.test(file.name);
    if (!supported || file.size < 1 || file.size > 5 * 1024 * 1024) {
      input.value = '';
      this.attachmentError.set('support.invalidAttachment');
      return;
    }
    this.selectedFile.set(file);
  }

  protected clearAttachment(input: HTMLInputElement): void {
    input.value = '';
    this.selectedFile.set(null);
    this.attachmentError.set('');
    input.focus();
  }

  protected attachmentSize(bytes: number): string {
    return new Intl.NumberFormat(this.i18n.language(), {
      style: 'unit', unit: 'kilobyte', maximumFractionDigits: 1,
    }).format(bytes / 1024);
  }

  protected download(ticket: Ticket, file: Evidence): void {
    const url = this.detailUrl(ticket.id) + '/attachments/' + encodeURIComponent(file.id);
    this.save(this.http.get(url, { responseType: 'blob' }), blob => {
      const objectUrl = URL.createObjectURL(blob);
      const anchor = this.document.createElement('a');
      anchor.href = objectUrl;
      anchor.download = file.fileName;
      anchor.click();
      setTimeout(() => URL.revokeObjectURL(objectUrl), 1000);
    });
  }

  protected loadOlder(): void {
    const id = this.id();
    const before = this.messages()[0]?.id;
    if (!id || before === undefined || this.busy()) return;
    this.save(this.http.get<Message[]>(this.detailUrl(id) + '/messages', { params: { before } }), rows => {
      if (this.id() !== id) return;
      this.history = [...rows.slice(-50), ...this.messages()];
      this.messages.set(this.history);
      this.loadedHistory = true;
      this.older.set(rows.length > 50);
    });
  }

  private save<T>(request: Observable<T>, onDone: (value: T) => void): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.actionError.set(false);
    request.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: item => { this.busy.set(false); onDone(item); },
      error: () => { this.busy.set(false); this.actionError.set(true); },
    });
  }

  private read() {
    const id = this.id();
    let params = new HttpParams().set('offset', this.offset());
    if (this.status()) params = params.set('status', this.status());
    const request: Observable<unknown> = id
      ? forkJoin({
        ticket: this.http.get<Ticket>(this.detailUrl(id)),
        messages: this.http.get<Message[]>(this.detailUrl(id) + '/messages'),
        attachments: this.http.get<Evidence[]>(this.detailUrl(id) + '/attachments'),
      }).pipe(tap(({ ticket, messages, attachments }) => {
        this.ticket.set(ticket);
        this.attachments.set(attachments);
        const recent = messages.slice(-50);
        const previous = this.messages();
        const log = this.log()?.nativeElement;
        const follow = !log || log.scrollHeight - log.scrollTop - log.clientHeight < 70 || recent.at(-1)?.mine;
        const earliest = recent[0]?.id ?? 0;
        this.messages.set([...this.history.filter(row => row.id < earliest), ...recent]);
        if (follow && previous.at(-1)?.id !== recent.at(-1)?.id) {
          afterNextRender(() => {
            const current = this.log()?.nativeElement;
            if (current && this.id() === id) current.scrollTop = current.scrollHeight;
          }, { injector: this.injector });
        }
        if (!this.loadedHistory) this.older.set(messages.length > 50);
      }))
      : this.http.get<Ticket[]>(this.api, { params }).pipe(tap(rows => {
        this.tickets.set(rows.slice(0, 20)); this.more.set(rows.length > 20);
      }));
    return request.pipe(
      tap(() => { this.fetching.set(false); this.loadError.set(false); }),
      catchError(() => { this.fetching.set(false); this.loadError.set(true); return EMPTY; }),
    );
  }

  private detailUrl(id: string): string { return this.api + '/' + encodeURIComponent(id); }

  protected localTime(date: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short',
    }).format(new Date(date));
  }

  private async connect(): Promise<void> {
    const hub = new HubConnectionBuilder().withUrl('/api/v1/support/live', {
      transport: HttpTransportType.LongPolling,
      accessTokenFactory: async () => {
        const user = this.auth.user();
        if (user && Date.parse(user.accessTokenExpiresAtUtc) - Date.now() < 30_000) await this.auth.refreshSession();
        return this.auth.accessToken() ?? '';
      },
    }).withAutomaticReconnect().build();
    this.hub = hub;
    hub.on('TicketsChanged', () => this.load());
    hub.onreconnected(() => this.load());
    try { await hub.start(); this.load(); }
    catch { /* Refresh the view on the existing timer when the live connection is unavailable. */ }
  }
}
