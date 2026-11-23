import { Skeleton } from '../shared/skeleton/skeleton';
import { DatePicker } from '../core/date-picker/date-picker';
import { DatePipe, DecimalPipe, KeyValuePipe, NgTemplateOutlet } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';

interface CancellationRule {
  minimumDaysBeforeCheckIn: number;
  accommodationRefundRate: number;
  refundServiceFee: boolean;
}
interface Policy {
  serviceFeeRate: number;
  largeStayThreshold: number;
  largeStayFeeRate: number;
  hostCommissionRate: number;
  negotiatedHoldMinutes: number;
  cancellationRules: CancellationRule[];
  coupons?: Record<string, Coupon> | null;
}
interface Coupon { discountRate: number; minimumSubtotal: number; maximumDiscount: number; lastValidDate: string; }
interface Snapshot { version: number; policy: Policy; }
interface Revision extends Snapshot { changedBy: string; changedAt: string; previous: Policy; }

function convertRates(policy: Policy, multiplier: number): Policy {
  const rate = (value: number) => Math.round(value * multiplier * 10_000) / 10_000;
  return {
    ...policy,
    serviceFeeRate: rate(policy.serviceFeeRate),
    largeStayFeeRate: rate(policy.largeStayFeeRate),
    hostCommissionRate: rate(policy.hostCommissionRate),
    cancellationRules: policy.cancellationRules.map(rule => ({
      ...rule, accommodationRefundRate: rate(rule.accommodationRefundRate),
    })),
  };
}

@Component({
  imports: [DatePipe, DecimalPipe, FormsModule, KeyValuePipe, NgTemplateOutlet, RouterLink, TranslatePipe, DatePicker, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './booking-policy.html',
  styleUrl: './operations.css',
})
export class AdminBookingPolicy {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly url = '/api/v1/admin/booking-policy';
  protected readonly version = signal(0);
  protected readonly draft = signal<Policy | null>(null);
  protected readonly coupons = signal<(Coupon & { code: string })[]>([]);
  protected readonly history = signal<Revision[]>([]);
  protected readonly more = signal(false);
  protected readonly historyBusy = signal(false);
  protected readonly historyProblem = signal(false);
  protected readonly busy = signal(true);
  protected readonly message = signal('');
  protected readonly error = signal(false);

  constructor() { afterNextRender(() => this.reload()); }

  protected reload(): void {
    this.busy.set(true);
    this.notify('');
    this.http.get<Snapshot>(this.url).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: snapshot => { this.read(snapshot); this.loadHistory(); },
      error: () => { this.busy.set(false); this.notify('operations.failed', true); },
    });
  }

  protected addRule(policy: Policy): void {
    const used = new Set(policy.cancellationRules.map(rule => rule.minimumDaysBeforeCheckIn));
    const next = Array.from({ length: 21 }, (_, day) => day).find(day => !used.has(day))!;
    policy.cancellationRules.push({ minimumDaysBeforeCheckIn: next, accommodationRefundRate: 0, refundServiceFee: false });
  }

  protected save(policy: Policy): void {
    if (this.busy()) return;
    const couponPairs = this.coupons().map(({ code, discountRate, ...item }) =>
      [code.trim().toUpperCase(), { ...item, discountRate: Math.round(discountRate * 100) / 10_000 }] as const);
    if (new Set(couponPairs.map(([code]) => code)).size !== couponPairs.length) {
      this.notify('coupon.duplicate', true);
      return;
    }
    this.busy.set(true);
    this.notify('');
    this.http.put<Snapshot>(this.url, {
      version: this.version(), policy: { ...convertRates(policy, 0.01), coupons: Object.fromEntries(couponPairs) },
    })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: snapshot => { this.read(snapshot); this.notify('policy.saved'); this.loadHistory(); },
        error: (response: HttpErrorResponse) => {
          this.busy.set(false);
          const message = response.status === 409 ? 'policy.stale' :
            response.status === 400 ? 'policy.invalid' : 'operations.failed';
          this.notify(message, true);
        },
      });
  }

  protected loadHistory(more = false): void {
    const before = more ? this.history().at(-1)?.version : undefined;
    this.historyBusy.set(true);
    this.historyProblem.set(false);
    this.http.get<Revision[]>(this.url + '/history', { params: before === undefined ? {} : { before } })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: rows => {
          this.history.set(more ? [...this.history(), ...rows] : rows);
          this.more.set(rows.length === 20);
          this.historyBusy.set(false);
        },
        error: () => { this.historyBusy.set(false); this.historyProblem.set(true); },
      });
  }

  private read(snapshot: Snapshot): void {
    this.version.set(snapshot.version);
    this.draft.set(convertRates(snapshot.policy, 100));
    this.coupons.set(Object.entries(snapshot.policy.coupons ?? {}).map(([code, item]) =>
      ({ code, ...item, discountRate: Math.round(item.discountRate * 10_000) / 100 })));
    this.busy.set(false);
  }

  protected addCoupon(): void {
    this.coupons.update(rows => [...rows, { code: '', discountRate: 5, minimumSubtotal: 0, maximumDiscount: 100, lastValidDate: '' }]);
  }

  protected removeCoupon(index: number): void {
    this.coupons.update(rows => rows.filter((_, current) => current !== index));
  }

  private notify(message: string, error = false): void {
    this.message.set(message);
    this.error.set(error);
  }
}
