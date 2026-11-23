import { Skeleton } from '../../shared/skeleton/skeleton';
import { DecimalPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { forkJoin } from 'rxjs';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

interface ReviewRow { bookingId: string; amountCents: number; transactionId?: number; disposition?: string; }
interface Inquiry {
  state: string; transactionId: string | null; orderId: string | null;
  providerAmount: number | null; currency: string | null; matches: boolean;
}

@Component({
  imports: [DecimalPipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './payment-review.html',
  styleUrls: ['../operations.css', './payment-review.css'],
})
export class PaymentReview {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly route = inject(ActivatedRoute);
  private readonly url = '/api/v1/finance/payment-review';
  protected readonly i18n = inject(I18nService);
  protected readonly groups = signal<{ key: string; rows: ReviewRow[]; experience?: boolean }[]>([]);
  protected readonly enabled = signal(false);
  protected readonly offset = signal(0);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly busy = signal(false);
  protected readonly inquiryFailed = signal(false);
  protected readonly selected = signal<{ bookingId: string; result: Inquiry } | null>(null);
  protected readonly reference = signal('');

  constructor() {
    afterNextRender(() => {
      this.route.queryParamMap.pipe(takeUntilDestroyed(this.destroy)).subscribe(params => this.reference.set(params.get('bookingId') ?? ''));
      this.load(0);
    });
  }

  protected load(offset: number): void {
    this.failed.set(false);
    this.loading.set(true);
    const params = { offset };
    forkJoin({
      receipts: this.http.get<ReviewRow[]>(this.url, { params }),
      intents: this.http.get<ReviewRow[]>(this.url + '/unresolved-intents', { params }),
      experiences: this.http.get<(Omit<ReviewRow, 'bookingId'> & { reservationId: string })[]>('/api/v1/finance/experience-payments', { params }),
      capabilities: this.http.get<{ inquiry: boolean }>(this.url + '/capabilities'),
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: ({ receipts, intents, experiences, capabilities }) => {
        this.groups.set([{ key: 'review.intents', rows: intents }, { key: 'review.receipts', rows: receipts },
          { key: 'experience.paymentReview', experience: true,
            rows: experiences.map(row => ({ ...row, bookingId: row.reservationId })) }]);
        this.enabled.set(capabilities.inquiry);
        this.offset.set(offset);
        this.loading.set(false);
      },
      error: () => { this.failed.set(true); this.loading.set(false); },
    });
  }

  protected more(): boolean { return this.groups().some(group => group.rows.length === 50); }

  protected submit(event: SubmitEvent, bookingId: string): void {
    event.preventDefault();
    this.inquire(bookingId.trim());
  }

  protected inquire(bookingId: string): void {
    if (!this.enabled() || this.busy() || !bookingId) return;
    this.busy.set(true);
    this.inquiryFailed.set(false);
    this.selected.set(null);
    this.http.post<Inquiry>(this.url + '/' + encodeURIComponent(bookingId) + '/inquiry', {})
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: result => { this.selected.set({ bookingId, result }); this.busy.set(false); },
        error: () => { this.inquiryFailed.set(true); this.busy.set(false); },
      });
  }
}
