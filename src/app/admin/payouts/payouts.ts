import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { Observable } from 'rxjs';
import { Payout, PayoutApi } from '../../core/bookings/payout-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './payouts.html',
  styleUrls: ['../operations.css', './payouts.css'],
})
export class PayoutsPage {
  private readonly api = inject(PayoutApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly rows = signal<Payout[]>([]);
  protected readonly offset = signal(0);
  protected readonly status = signal('');
  protected readonly busy = signal(false);

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset: number): void {
    this.busy.set(true);
    this.api.queue(offset).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => { this.rows.set(rows); this.offset.set(offset); this.busy.set(false); },
      error: () => this.finish('payout.error'),
    });
  }

  protected claim(id: string): void { this.save(this.api.claim(id), 'payout.state.Processing'); }

  protected record(event: SubmitEvent, item: Payout): void {
    event.preventDefault();
    const fields = new FormData(event.currentTarget as HTMLFormElement);
    this.save(this.api.record(item.id, String(fields.get('reference')), Number(fields.get('amount'))), 'payout.state.Recorded');
  }

  private save(request: Observable<Payout>, message: string): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.status.set('');
    request.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.finish(message); this.load(this.offset()); },
      error: () => this.finish('payout.error'),
    });
  }

  private finish(message: string): void { this.status.set(message); this.busy.set(false); }
}
