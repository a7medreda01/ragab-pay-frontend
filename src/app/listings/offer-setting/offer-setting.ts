import { Skeleton } from '../../shared/skeleton/skeleton';
import { ChangeDetectionStrategy, Component, DestroyRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { NegotiationApi, OfferSetting as Setting } from '../../core/bookings/negotiation-api';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

@Component({
  selector: 'app-offer-setting',
  imports: [TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './offer-setting.html',
  styleUrl: './offer-setting.css',
})
export class OfferSetting {
  readonly listingId = input.required<string>();
  private readonly api = inject(NegotiationApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly setting = signal<Setting | null>(null);
  protected readonly busy = signal(false);
  protected readonly status = signal('');

  protected open(event: Event): void {
    if (!(event.currentTarget as HTMLDetailsElement).open || this.setting() || this.busy()) return;
    this.busy.set(true);
    this.status.set('');
    this.api.settings(this.listingId()).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: value => { this.setting.set(value); this.busy.set(false); },
      error: () => { this.status.set('offers.loadError'); this.busy.set(false); },
    });
  }

  protected save(event: SubmitEvent): void {
    event.preventDefault();
    if (this.busy()) return;
    const data = new FormData(event.currentTarget as HTMLFormElement);
    const enabled = data.has('enabled');
    const value = { enabled, minimumSubtotal: enabled ? Number(data.get('minimum')) : 0 };
    this.busy.set(true);
    this.status.set('');
    this.api.saveSettings(this.listingId(), value).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.setting.set(value); this.status.set('offers.saved'); this.busy.set(false); },
      error: () => { this.status.set('offers.actionError'); this.busy.set(false); },
    });
  }
}
