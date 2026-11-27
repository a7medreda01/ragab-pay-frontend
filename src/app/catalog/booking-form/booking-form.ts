import { DatePicker, cairoToday, nextCalendarDay } from '../../core/date-picker/date-picker';
import { CurrencyPipe } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Router, RouterLink } from '@angular/router';
import { AuthService } from '../../core/auth/auth.service';
import { BookingApi, BookingQuote, BookingReceipt, StayRequest } from '../../core/bookings/booking-api';
import { PaymentIntentService } from '../../payments/payment-gateway/payment-intent.service';
import { NegotiationApi } from '../../core/bookings/negotiation-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';
import { Listing } from '../listing';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  selector: 'app-booking-form',
  imports: [CurrencyPipe, RouterLink, TranslatePipe, DatePicker, Icon],
  templateUrl: './booking-form.html',
  styleUrl: './booking-form.css',
})
export class BookingForm {
  protected readonly today = cairoToday();
  protected readonly nextDay = nextCalendarDay;
  readonly listing = input.required<Listing>();
  private readonly http = inject(HttpClient);
  private readonly api = inject(BookingApi);
  private readonly paymentIntents = inject(PaymentIntentService);
  private readonly negotiations = inject(NegotiationApi);
  private readonly router = inject(Router);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly auth = inject(AuthService);
  protected readonly i18n = inject(I18nService);
  protected readonly saving = signal(false);
  protected readonly signingIn = signal(false);
  protected readonly signInError = signal('');
  protected readonly error = signal('');
  protected readonly quote = signal<BookingQuote | null>(null);
  protected readonly receipt = signal<BookingReceipt | null>(null);
  protected readonly negotiable = signal(false);
  protected readonly unavailableDates = signal<string[]>([]);
  protected readonly selectedPeriod = signal<'Night' | 'Week' | 'Month' | 'Year'>('Night');
  private attempt: { stay: StayRequest; key: string } | null = null;

  constructor() {
    afterNextRender(() => {
      const id = this.listing().id;
      this.negotiations.enabled(id).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
        next: setting => this.negotiable.set(setting.enabled),
        error: () => this.negotiable.set(false),
      });
      const end = new Date(new Date(this.today + 'T00:00:00Z').valueOf() + 180 * 86_400_000).toISOString().slice(0, 10);
      this.api.availability(id, this.today, end).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
        next: dates => this.unavailableDates.set(dates),
        error: () => {},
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
      error: (err: HttpErrorResponse) => {
        this.saving.set(false);
        const msg = String(err.error?.error ?? err.error?.message ?? err.error?.detail ?? '');
        this.error.set(err.status === 400 || msg.includes('OfferBelowMinimum') ? 'offers.belowMinimum' : 'offers.actionError');
      },
    });
  }

  protected clearQuote(): void {
    this.quote.set(null);
    this.error.set('');
  }

  protected selectPeriod(period: 'Night' | 'Week' | 'Month' | 'Year', arrival: DatePicker, departure: DatePicker): void {
    this.selectedPeriod.set(period);
    this.applyPeriodDates(period, arrival, departure);
    this.clearQuote();
  }

  protected onArrivalChange(arrival: DatePicker, departure: DatePicker): void {
    if (this.selectedPeriod() !== 'Night') this.applyPeriodDates(this.selectedPeriod(), arrival, departure);
    this.clearQuote();
  }

  private applyPeriodDates(period: 'Night' | 'Week' | 'Month' | 'Year', arrival: DatePicker, departure: DatePicker): void {
    const start = arrival.value() || this.today;
    if (!arrival.value()) arrival.value.set(start);
    const days = period === 'Year' ? 365 : period === 'Month' ? 30 : period === 'Week' ? 7 : 1;
    const end = new Date(new Date(start + 'T00:00:00Z').valueOf() + days * 86_400_000).toISOString().slice(0, 10);
    departure.value.set(end);
  }

  protected async signIn(event: SubmitEvent, prompt: HTMLDialogElement): Promise<void> {
    event.preventDefault();
    if (this.signingIn()) return;
    const form = event.currentTarget as HTMLFormElement;
    const credentials = new FormData(form);
    this.signingIn.set(true);
    this.signInError.set('');
    try {
      await this.auth.login(String(credentials.get('email')).trim(), String(credentials.get('password')));
      form.reset();
      prompt.close();
    } catch (error) {
      this.signInError.set(error instanceof HttpErrorResponse && error.status === 401
        ? 'account.credentials' : 'account.failure');
    } finally {
      this.signingIn.set(false);
    }
  }

  protected book(event: SubmitEvent, priceDialog: HTMLDialogElement): void {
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
        if (!priceDialog.open) priceDialog.showModal();
      },
      error: () => { this.error.set('booking.requestError'); this.saving.set(false); },
    });
  }

  protected reserve(priceDialog: HTMLDialogElement): void {
    const price = this.quote();
    if (!this.attempt || !price?.available || !this.auth.user() || this.saving()) return;
    const stay = this.attempt.stay;
    const item = this.listing();
    this.paymentIntents.set({
      kind: 'stay',
      title: item.name,
      subtitle: `${stay.checkIn} → ${stay.checkOut} · ${stay.guests}`,
      returnUrl: '/stay/' + item.id,
      subtotal: price.subtotal,
      serviceFee: price.serviceFee,
      total: price.total,
      idempotencyKey: this.attempt.key,
      stay,
    });
    priceDialog.close();
    void this.router.navigateByUrl('/payment-gateway');
  }

}
