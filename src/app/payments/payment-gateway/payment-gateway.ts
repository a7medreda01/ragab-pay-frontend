import { CurrencyPipe } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormsModule } from '@angular/forms';
import { Router, RouterLink } from '@angular/router';
import { switchMap } from 'rxjs';
import { BookingApi } from '../../core/bookings/booking-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { PaymentIntent, PaymentIntentService } from './payment-intent.service';

interface ConfirmedReceipt {
  bookingId: string;
  kind: 'stay' | 'service';
  title: string;
  subtitle: string;
  total: number;
  methodLabel: string;
  paidAt: string;
}

@Component({
  selector: 'app-payment-gateway',
  imports: [CurrencyPipe, FormsModule, RouterLink],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './payment-gateway.html',
  styleUrl: './payment-gateway.css',
})
export class PaymentGatewayPage {
  private readonly http = inject(HttpClient);
  private readonly bookingApi = inject(BookingApi);
  private readonly router = inject(Router);
  private readonly destroy = inject(DestroyRef);
  protected readonly intents = inject(PaymentIntentService);
  protected readonly i18n = inject(I18nService);
  protected readonly ar = computed(() => this.i18n.language() === 'ar');

  protected readonly intent = this.intents.current;
  protected readonly method = signal<'card' | 'wallet'>('card');
  protected readonly processing = signal(false);
  protected readonly errorMsg = signal('');
  protected readonly confirmed = signal<ConfirmedReceipt | null>(null);

  protected cardName = '';
  protected cardNumber = '';
  protected cardExpiry = '';
  protected cardCvv = '';
  protected walletPhone = '';

  protected formatCard(value: string): void {
    const digits = value.replace(/\D/g, '').slice(0, 16);
    this.cardNumber = digits.replace(/(\d{4})(?=\d)/g, '$1 ');
  }

  protected formatExpiry(value: string): void {
    const digits = value.replace(/\D/g, '').slice(0, 4);
    this.cardExpiry = digits.length > 2 ? digits.slice(0, 2) + '/' + digits.slice(2) : digits;
  }

  protected cancel(): void {
    const current = this.intent();
    this.intents.clear();
    void this.router.navigateByUrl(current?.returnUrl || '/');
  }

  protected pay(event: SubmitEvent): void {
    event.preventDefault();
    const current = this.intent();
    if (!current || this.processing()) return;

    if (this.method() === 'card') {
      const digits = this.cardNumber.replace(/\D/g, '');
      if (digits.length < 12 || this.cardExpiry.length < 4 || this.cardCvv.trim().length < 3 || this.cardName.trim().length < 2) {
        this.errorMsg.set(this.ar() ? 'يرجى إدخال بيانات البطاقة بشكل صحيح.' : 'Please enter valid card details.');
        return;
      }
    } else {
      const digits = this.walletPhone.replace(/\D/g, '');
      if (digits.length < 10) {
        this.errorMsg.set(this.ar() ? 'يرجى إدخال رقم محفظة صحيح.' : 'Please enter a valid wallet number.');
        return;
      }
    }

    this.errorMsg.set('');
    this.processing.set(true);

    if (current.kind === 'stay') {
      this.bookingApi.reserve(current.stay, current.idempotencyKey, current.total).pipe(
        switchMap(receipt =>
          this.http.post('/api/v1/bookings/' + receipt.id + '/simulate', {}).pipe(
            switchMap(() => [receipt.id])
          )
        ),
        takeUntilDestroyed(this.destroy)
      ).subscribe({
        next: bookingId => this.onPaid(current, bookingId),
        error: err => this.onError(err),
      });
    } else {
      this.http.post<{ id: string }>('/api/v1/experiences/' + current.activityId + '/reserve', {
        id: current.idempotencyKey,
        slot: current.slotId,
        attendees: current.attendees,
        expectedTotal: current.total,
      }).pipe(
        switchMap(res =>
          this.http.post('/api/v1/experiences/reservations/' + res.id + '/simulate', {}).pipe(
            switchMap(() => [res.id])
          )
        ),
        takeUntilDestroyed(this.destroy)
      ).subscribe({
        next: bookingId => this.onPaid(current, bookingId),
        error: err => this.onError(err),
      });
    }
  }

  private onPaid(current: PaymentIntent, bookingId: string): void {
    const methodLabel = this.method() === 'card'
      ? (this.ar() ? 'بطاقة بنكية' : 'Bank card')
      : (this.ar() ? 'محفظة إلكترونية' : 'Mobile wallet');

    const paidAt = new Intl.DateTimeFormat(this.ar() ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo',
      dateStyle: 'medium',
      timeStyle: 'short',
    }).format(new Date());

    this.confirmed.set({
      bookingId,
      kind: current.kind,
      title: current.title,
      subtitle: current.subtitle,
      total: current.total,
      methodLabel,
      paidAt,
    });
    this.intents.clear();
    this.processing.set(false);
  }

  private onError(err: unknown): void {
    this.processing.set(false);
    if (err instanceof HttpErrorResponse) {
      if (err.status === 409) {
        this.errorMsg.set(this.ar() ? 'عذراً، الموعد أو التواريخ لم تعد متاحة. لم يتم خصم أي مبلغ.' : 'Selected dates or session are no longer available. No charge was made.');
        return;
      }
      if (err.status === 412) {
        this.errorMsg.set(this.ar() ? 'تغيّر السعر، يرجى العودة وإعادة حساب السعر.' : 'The price changed. Please go back and request a new quote.');
        return;
      }
      const msg = err.error?.detail || err.error?.title;
      if (typeof msg === 'string' && msg) {
        this.errorMsg.set(msg);
        return;
      }
    }
    this.errorMsg.set(this.ar() ? 'تعذرت عملية الدفع. يرجى المحاولة مرة أخرى.' : 'Payment could not be completed. Please try again.');
  }
}
