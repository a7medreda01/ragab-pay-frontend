import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { forkJoin } from 'rxjs';
import { Payout, PayoutApi } from '../../core/bookings/payout-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

interface Balance { simulation: boolean; held: number; released: number; currency: 'EGP'; }

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './earnings.html',
  styleUrl: './earnings.css',
})
export class Earnings {
  private readonly http = inject(HttpClient);
  private readonly payouts = inject(PayoutApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly balance = signal<Balance[] | null>(null);
  protected readonly failed = signal(false);
  protected readonly history = signal<Payout[]>([]);
  protected readonly offset = signal(0);
  protected readonly busy = signal(false);
  protected readonly status = signal('');
  private attempt?: { id: string; simulation: boolean; amount: number };

  constructor() { afterNextRender(() => this.load()); }

  protected load(offset = this.offset()): void {
    this.failed.set(false);
    this.busy.set(true);
    forkJoin({ balances: this.http.get<Balance[]>('/api/v1/host/earnings'), history: this.payouts.history(offset) })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: ({ balances, history }) => {
        this.balance.set(balances); this.history.set(history); this.offset.set(offset); this.busy.set(false);
      },
      error: () => { this.failed.set(true); this.busy.set(false); },
    });
  }

  protected request(row: Balance): void {
    if (this.busy() || row.released <= 0) return;
    if (!this.attempt || this.attempt.simulation !== row.simulation || this.attempt.amount !== row.released) {
      this.attempt = { id: globalThis.crypto.randomUUID(), simulation: row.simulation, amount: row.released };
    }
    this.busy.set(true);
    this.status.set('');
    this.payouts.request(this.attempt.id, row.simulation, row.released).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: payout => { this.attempt = undefined; this.status.set('payout.state.' + payout.state); this.load(0); },
      error: () => { this.status.set('payout.error'); this.load(); },
    });
  }
}
