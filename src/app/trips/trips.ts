import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe, DatePipe } from '@angular/common';
import { HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { map } from 'rxjs';
import { AuthService } from '../core/auth/auth.service';
import { BookingApi, BookingReceipt } from '../core/bookings/booking-api';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { I18nService } from '../core/i18n/i18n.service';
import { CheckoutActions } from '../payments/checkout-actions/checkout-actions';
import { AccessPassView } from '../payments/access-pass/access-pass';
import { Refund, RefundApi } from '../core/bookings/refund-api';
import { Icon } from '../core/icons/icon';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [CurrencyPipe, DatePipe, RouterLink, TranslatePipe, CheckoutActions, AccessPassView, Icon, Skeleton],
  templateUrl: './trips.html',
  styleUrls: ['./trips.css', '../shared/guest-collection.css'],
})
export class Trips {
  private readonly api = inject(BookingApi);
  private readonly refunds = inject(RefundApi);
  private readonly auth = inject(AuthService);
  private readonly route = inject(ActivatedRoute);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly bookings = signal<BookingReceipt[]>([]);
  protected readonly status = signal<'loading' | 'ready' | 'login' | 'error'>('loading');
  protected readonly cancelling = signal(false);
  protected readonly cancelError = signal(false);
  protected readonly more = signal(false);
  protected readonly page = signal(0);
  protected readonly cancellation = signal<Refund | null>(null);
  protected readonly focusedBooking = signal('');
  private readonly pageSize = 20;

  constructor() {
    afterNextRender(async () => {
      this.focusedBooking.set(this.route.snapshot.queryParamMap.get('bookingId') ?? '');
      if (this.auth.user() || ((this.focusedBooking() || this.auth.hasSessionHint()) && await this.auth.ensureSession())) {
        this.route.queryParamMap.pipe(takeUntilDestroyed(this.destroyRef)).subscribe(params => {
          this.focusedBooking.set(params.get('bookingId') ?? '');
          this.load(0);
        });
      }
      else this.status.set('login');
    });
  }

  protected load(page = this.page()): void {
    this.cancellation.set(null);
    this.status.set('loading');
    const focused = this.focusedBooking();
    const request = focused ? this.api.get(focused).pipe(map(row => [row])) : this.api.list(page * this.pageSize, this.pageSize + 1);
    request.pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: rows => {
        this.bookings.set(rows.slice(0, this.pageSize)); this.more.set(rows.length > this.pageSize);
        this.page.set(page); this.status.set('ready');
      },
      error: (error: HttpErrorResponse) => this.status.set(error.status === 401 ? 'login' : 'error'),
    });
  }

  protected preview(id: string): void {
    if (this.cancelling()) return;
    this.cancelling.set(true);
    this.cancelError.set(false);
    this.cancellation.set(null);
    this.refunds.preview(id).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: quote => { this.cancellation.set(quote); this.cancelling.set(false); },
      error: () => { this.cancelError.set(true); this.cancelling.set(false); },
    });
  }

  protected cancelPaid(quote: Refund): void {
    if (this.cancelling()) return;
    this.cancelling.set(true);
    this.cancelError.set(false);
    this.refunds.cancel(quote.bookingId, quote.amount).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: () => { this.cancelling.set(false); this.load(); },
      error: () => { this.cancellation.set(null); this.cancelError.set(true); this.cancelling.set(false); },
    });
  }

  protected cancel(id: string): void {
    if (this.cancelling()) return;
    this.cancelling.set(true);
    this.cancelError.set(false);
    this.api.cancel(id).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: row => {
        this.bookings.update(rows => rows.map(old => old.id === id ? row : old));
        this.cancelling.set(false);
      },
      error: () => { this.cancelling.set(false); this.cancelError.set(true); },
    });
  }
}
