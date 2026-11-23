import { CurrencyPipe } from '@angular/common';
import { afterNextRender, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { BookingApi, BookingReceipt } from '../../core/bookings/booking-api';
import { PaymentApi, PaymentCapabilities } from '../../core/bookings/payment-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';
import { CheckoutActions } from '../checkout-actions/checkout-actions';

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Icon, CheckoutActions],
  templateUrl: './stay-checkout.html',
  styleUrl: './stay-checkout.css',
})
export class StayCheckout {
  private readonly api = inject(BookingApi);
  private readonly payments = inject(PaymentApi);
  private readonly destroy = inject(DestroyRef);
  private readonly route = inject(ActivatedRoute);
  protected readonly i18n = inject(I18nService);
  protected readonly booking = signal<BookingReceipt | null>(null);
  protected readonly capabilities = signal<PaymentCapabilities | null>(null);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly busy = signal(false);
  protected readonly paymentError = signal(false);

  constructor() {
    afterNextRender(() => {
      this.load();
      this.payments.capabilities.pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: capabilities => this.capabilities.set(capabilities),
        error: () => this.capabilities.set({ simulation: false, paymob: false }),
      });
    });
  }

  protected load(): void {
    const id = this.route.snapshot.paramMap.get('id') ?? '';
    this.loading.set(true);
    this.failed.set(false);
    this.api.get(id).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: row => { this.booking.set(row); this.loading.set(false); },
      error: () => { this.failed.set(true); this.loading.set(false); },
    });
  }

  protected confirm(): void {
    const row = this.booking();
    if (!row || row.status !== 'Held' || this.busy() || !this.capabilities()?.simulation) return;
    this.busy.set(true);
    this.paymentError.set(false);
    this.payments.simulate(row.id).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: result => {
        this.busy.set(false);
        if (result.state === 'Paid') this.load();
        else this.paymentError.set(true);
      },
      error: () => { this.busy.set(false); this.paymentError.set(true); this.load(); },
    });
  }
}
