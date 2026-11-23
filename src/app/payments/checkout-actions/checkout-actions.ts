import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, input, output, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { PaymentApi, PaymentCapabilities } from '../../core/bookings/payment-api';

@Component({
  selector: 'app-checkout-actions',
  imports: [TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './checkout-actions.html',
  styleUrl: './checkout-actions.css',
})
export class CheckoutActions {
  readonly bookingId = input.required<string>();
  readonly experience = input(false);
  readonly confirmed = output<void>();
  private readonly api = inject(PaymentApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly capabilities = signal<PaymentCapabilities | null>(null);
  protected readonly busy = signal(false);
  protected readonly status = signal('');

  constructor() {
    afterNextRender(() => this.api.capabilities.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: capabilities => this.capabilities.set(capabilities),
      error: () => this.capabilities.set(null),
    }));
  }

  protected start(event: SubmitEvent, phone: string): void {
    event.preventDefault();
    if (this.busy()) return;
    this.busy.set(true);
    this.status.set('');
    this.api.checkout(this.bookingId(), phone, this.experience()).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: response => {
        if (response.url) {
          const url = new URL(response.url);
          if (url.origin === 'https://accept.paymob.com') {
            globalThis.location.assign(url.href);
            return;
          }
          this.finish('payments.error');
        } else if (response.state === 'Paid') {
          this.confirmed.emit();
          this.finish('');
        } else {
          this.finish('payments.pending');
        }
      },
      error: () => this.finish('payments.error'),
    });
  }

  protected simulate(): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.status.set('');
    this.api.simulate(this.bookingId(), this.experience()).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.finish(''); this.confirmed.emit(); },
      error: () => this.finish('payments.error'),
    });
  }

  private finish(message: string): void { this.busy.set(false); this.status.set(message); }
}
