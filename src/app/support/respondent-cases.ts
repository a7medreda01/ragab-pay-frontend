import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';

interface RespondentCase {
  id: string;
  bookingId: string;
  dispute: { claimedAmount: number; reason: string; awardedAmount: number | null; decisionNote: string | null; response: string | null; settlementRecordedAt: string | null };
}

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './respondent-cases.html',
  styleUrl: '../admin/operations.css',
})
export class RespondentCases {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly url = '/api/v1/support/disputes';
  protected readonly rows = signal<RespondentCase[]>([]);
  protected readonly busy = signal(true);
  protected readonly error = signal(false);
  protected readonly offset = signal(0);
  protected readonly more = signal(false);

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset: number): void {
    this.busy.set(true);
    this.error.set(false);
    this.http.get<RespondentCase[]>(this.url, { params: { offset } }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.rows.set(rows.slice(0, 20));
        this.offset.set(offset);
        this.more.set(rows.length > 20);
        this.busy.set(false);
      },
      error: () => { this.error.set(true); this.busy.set(false); },
    });
  }

  protected respond(event: SubmitEvent, id: string, text: string): void {
    event.preventDefault();
    if (this.busy() || !text.trim()) return;
    this.busy.set(true);
    this.error.set(false);
    this.http.post<RespondentCase>(this.url + '/' + id + '/reply', { text: text.trim() })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: row => { this.rows.update(rows => rows.map(current => current.id === id ? row : current)); this.busy.set(false); },
        error: () => { this.error.set(true); this.busy.set(false); },
      });
  }
}
