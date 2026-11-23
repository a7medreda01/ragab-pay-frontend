import { DatePicker, cairoToday, nextCalendarDay } from '../../core/date-picker/date-picker';
import { CurrencyPipe } from '@angular/common';
import { HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Router, RouterLink } from '@angular/router';
import { AuthService } from '../../core/auth/auth.service';
import { BookingApi, BookingQuote, BookingReceipt, StayRequest } from '../../core/bookings/booking-api';
import { NegotiationApi } from '../../core/bookings/negotiation-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Listing } from '../listing';
import { CheckoutActions } from '../../payments/checkout-actions/checkout-actions';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  selector: 'app-booking-form',
  imports: [CurrencyPipe, RouterLink, TranslatePipe, DatePicker, CheckoutActions],
  templateUrl: './booking-form.html',
  styleUrl: './booking-form.css',
})
export class BookingForm {
  protected readonly today = cairoToday();
  protected readonly nextDay = nextCalendarDay;
  readonly listing = input.required<Listing>();
  private readonly api = inject(BookingApi);
  private readonly negotiations = inject(NegotiationApi);
  private readonly router = inject(Router);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly auth = inject(AuthService);
  protected readonly i18n = inject(I18nService);
  protected readonly saving = signal(false);
  protected readonly error = signal('');
  protected readonly quote = signal<BookingQuote | null>(null);
  protected readonly receipt = signal<BookingReceipt | null>(null);
  protected readonly negotiable = signal(false);
  private attempt: { stay: StayRequest; key: string } | null = null;

  constructor() {
    afterNextRender(() => {
      this.negotiations.enabled(this.listing().id).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
        next: setting => this.negotiable.set(setting.enabled),
        error: () => this.negotiable.set(false),
      });
    });
  }

  protected createOffer(event: SubmitEvent, subtotal: string): void {
    event.preventDefault();
    if (!this.attempt || !this.quote()?.available || !this.auth.user() || this.saving()) return;
    this.saving.set(true);
    this.error.set('');
    this.negotiations.create(this.attempt.stay, Number(subtotal)).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: offer => { this.saving.set(false); void this.router.navigate(['/offers', offer.id]); },
      error: () => { this.saving.set(false); this.error.set('offers.actionError'); },
    });
  }

  protected clearQuote(): void {
    this.quote.set(null);
    this.error.set('');
  }

  protected book(event: SubmitEvent): void {
    event.preventDefault();
    if (this.saving()) return;
    const form = new FormData(event.currentTarget as HTMLFormElement);
    const stay: StayRequest = {
      listingId: this.listing().id, checkIn: String(form.get('checkIn')),
      checkOut: String(form.get('checkOut')), guests: Number(form.get('guests')),
      couponCode: String(form.get('couponCode') ?? '').trim() || undefined,
    };
    if (JSON.stringify(this.attempt?.stay) !== JSON.stringify(stay))
      this.attempt = { stay, key: globalThis.crypto.randomUUID() };
    this.clearQuote();
    this.saving.set(true);
    this.api.quote(stay).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: quote => {
        this.quote.set(quote);
        this.saving.set(false);
        if (quote.available && this.auth.user()) this.reserve(quote);
      },
      error: () => { this.error.set('booking.requestError'); this.saving.set(false); },
    });
  }

  protected reserve(price = this.quote()): void {
    if (!this.attempt || !price?.available || !this.auth.user() || this.saving()) return;
    this.saving.set(true);
    this.error.set('');
    this.api.reserve(this.attempt.stay, this.attempt.key, price.total).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: receipt => { this.receipt.set(receipt); this.saving.set(false); },
      error: (error: HttpErrorResponse) => {
        if (error.status === 412) {
          this.quote.set(null);
          this.attempt = null;
        }
        this.error.set(error.status === 412 ? 'booking.priceChanged' :
          error.status === 409 ? 'booking.datesUnavailable' : 'booking.requestError');
        this.saving.set(false);
      },
    });
  }

  protected openTrips(): void { void this.router.navigate(['/trips']); }
}
