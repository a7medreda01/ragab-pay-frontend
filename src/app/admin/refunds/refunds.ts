import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { Refund, RefundApi } from '../../core/bookings/refund-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './refunds.html',
  styleUrls: ['../operations.css', './refunds.css'],
})
export class RefundsPage {
  private readonly api = inject(RefundApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly rows = signal<Refund[]>([]);
  protected readonly busy = signal(false);
  protected readonly offset = signal(0);
  protected readonly status = signal('');

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset: number): void {
    this.busy.set(true);
    this.api.queue(offset).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => { this.rows.set(rows); this.offset.set(offset); this.busy.set(false); },
      error: () => this.finish('refund.error'),
    });
  }

  protected record(event: SubmitEvent, item: Refund): void {
    event.preventDefault();
    if (this.busy()) return;
    const values = new FormData(event.currentTarget as HTMLFormElement);
    const transaction = Number(values.get('transaction'));
    const amount = Number(values.get('amount'));
    if (!Number.isSafeInteger(transaction) || transaction <= 0 || amount !== item.amount) {
      this.finish('refund.error');
      return;
    }
    this.busy.set(true);
    this.status.set('');
    this.api.record(item.bookingId, transaction, amount).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => {
        this.finish('refund.state.Recorded');
        this.load(this.offset());
      },
      error: () => this.finish('refund.error'),
    });
  }

  protected claim(id: string): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.status.set('');
    this.api.claim(id).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => this.load(this.offset()),
      error: () => this.finish('refund.error'),
    });
  }

  private finish(message: string): void { this.status.set(message); this.busy.set(false); }
}
