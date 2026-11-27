import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { forkJoin } from 'rxjs';
import { Payout, PayoutApi } from '../../core/bookings/payout-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

interface Balance {
  simulation: boolean;
  held: number;
  released: number;
  pendingPayout?: number;
  currency: 'EGP';
}

interface EarningLedgerItem {
  id: string;
  kind: 'Stay' | 'Service';
  title: string;
  amount: number;
  simulation: boolean;
  status: 'Held' | 'Released' | 'PendingPayout' | 'PaidOut';
  recordedAt: string;
  releasedAt?: string | null;
  checkInDate: string;
  bookingStatus: string;
}

@Component({
  imports: [CurrencyPipe, FormsModule, RouterLink, TranslatePipe, Skeleton],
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
  protected readonly ledger = signal<EarningLedgerItem[]>([]);
  protected readonly failed = signal(false);
  protected readonly history = signal<Payout[]>([]);
  protected readonly offset = signal(0);
  protected readonly busy = signal(false);
  protected readonly status = signal('');
  protected readonly modalError = signal('');

  protected readonly modalTarget = signal<Balance | null>(null);
  protected readonly selectedPayout = signal<Payout | null>(null);
  protected readonly selectedLedger = signal<EarningLedgerItem | null>(null);

  protected withdrawAmount = 0;
  protected payoutMethod: 'vodafone' | 'instapay' | 'bank' = 'vodafone';
  protected payoutPhone = '';
  protected payoutInstapay = '';
  protected payoutBankName = '';
  protected payoutIban = '';

  private attempt?: { id: string; amount: number };

  constructor() { afterNextRender(() => this.load()); }

  protected load(offset = this.offset()): void {
    this.failed.set(false);
    this.busy.set(true);
    forkJoin({
      balances: this.http.get<Balance[]>('/api/v1/host/earnings'),
      ledger: this.http.get<EarningLedgerItem[]>('/api/v1/host/earnings/ledger?offset=' + offset),
      history: this.payouts.history(offset),
    })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: ({ balances, ledger, history }) => {
          this.balance.set(balances);
          this.ledger.set(ledger);
          this.history.set(history);
          this.offset.set(offset);
          this.busy.set(false);
        },
        error: () => { this.failed.set(true); this.busy.set(false); },
      });
  }

  protected openWithdraw(row: Balance): void {
    if (this.busy() || row.released <= 0) return;
    this.modalError.set('');
    this.withdrawAmount = Number(row.released.toFixed(2));
    this.modalTarget.set(row);
  }

  protected setPercent(row: Balance, ratio: number): void {
    const val = Math.max(1, Math.min(row.released, Math.floor(row.released * ratio * 100) / 100));
    this.withdrawAmount = ratio === 1 ? Number(row.released.toFixed(2)) : val;
  }

  protected closeWithdraw(): void {
    this.modalTarget.set(null);
    this.modalError.set('');
  }

  protected methodLabel(method: string): string {
    const ar = this.i18n.language() === 'ar';
    if (method === 'instapay') return ar ? 'إنستاباي' : 'InstaPay';
    if (method === 'bank') return ar ? 'تحويل بنكي' : 'Bank transfer';
    if (method === 'vodafone') return ar ? 'فودافون كاش' : 'Vodafone Cash';
    return ar ? 'تحويل مستحقات' : 'Payout';
  }

  protected formatDate(iso: string): string {
    try {
      return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
        timeZone: 'Africa/Cairo',
        dateStyle: 'medium',
        timeStyle: 'short',
      }).format(new Date(iso));
    } catch {
      return iso;
    }
  }

  protected ledgerStatusLabel(st: EarningLedgerItem['status']): string {
    const ar = this.i18n.language() === 'ar';
    if (st === 'Held') return ar ? 'معلق حتى الدخول' : 'Held';
    if (st === 'Released') return ar ? 'متاح للسحب' : 'Available';
    if (st === 'PendingPayout') return ar ? 'طلب سحب معلق' : 'Pending payout';
    return ar ? 'تم الصرف' : 'Paid out';
  }

  protected submitWithdraw(event: SubmitEvent): void {
    event.preventDefault();
    const row = this.modalTarget();
    if (!row || this.busy() || row.released <= 0) return;

    const amount = Number(Number(this.withdrawAmount).toFixed(2));
    if (!Number.isFinite(amount) || amount < 1 || amount > row.released) {
      this.modalError.set(
        this.i18n.language() === 'ar'
          ? `أدخل مبلغاً بين 1 ج.م. و ${row.released.toFixed(2)} ج.م.`
          : `Enter an amount between 1 EGP and ${row.released.toFixed(2)} EGP.`
      );
      return;
    }

    const destination =
      this.payoutMethod === 'vodafone'
        ? this.payoutPhone.trim()
        : this.payoutMethod === 'instapay'
          ? this.payoutInstapay.trim()
          : `${this.payoutBankName.trim()} - ${this.payoutIban.trim()}`;

    if (destination.length < 3) {
      this.modalError.set(this.i18n.language() === 'ar' ? 'يرجى إدخال بيانات الحساب/المحفظة بشكل صحيح.' : 'Enter valid destination account details.');
      return;
    }

    if (!this.attempt || this.attempt.amount !== amount) {
      this.attempt = { id: globalThis.crypto.randomUUID(), amount };
    }

    this.busy.set(true);
    this.status.set('');
    this.modalError.set('');

    this.payouts.request(this.attempt.id, amount, this.payoutMethod, destination)
      .pipe(takeUntilDestroyed(this.destroy))
      .subscribe({
        next: payout => {
          this.attempt = undefined;
          this.modalTarget.set(null);
          this.status.set('payout.state.' + payout.state);
          this.load(0);
        },
        error: (err: HttpErrorResponse) => {
          this.busy.set(false);
          this.modalError.set(
            err.error?.detail || err.error?.title ||
            (this.i18n.language() === 'ar' ? 'تعذر إرسال طلب السحب. راجع الرصيد وحاول مرة أخرى.' : 'Could not submit withdrawal request.')
          );
        },
      });
  }
}
