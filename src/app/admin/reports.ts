import { Skeleton } from '../shared/skeleton/skeleton';
import { DatePicker } from '../core/date-picker/date-picker';
import { DecimalPipe } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';

interface Day {
  date: string;
  bookings: number;
  sandboxPayments: number;
  sandboxAmount: number;
  simulatedPayments: number;
  simulatedAmount: number;
}
interface Report {
  days: Day[];
  queues: { openTickets: number; pendingDisputes: number; pendingRefunds: number; pendingPayouts: number };
}

@Component({
  imports: [DecimalPipe, RouterLink, TranslatePipe, DatePicker, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './reports.html',
  styleUrl: './operations.css',
})
export class AdminReports {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  protected readonly today = new Date().toISOString().slice(0, 10);
  protected readonly firstDate = new Date(Date.now() - 29 * 86_400_000).toISOString().slice(0, 10);
  protected readonly report = signal<Report | null>(null);
  protected readonly busy = signal(true);
  protected readonly problem = signal('');
  protected readonly peak = computed(() =>
    Math.max(1, ...(this.report()?.days.map(day => day.bookings) ?? [])));
  protected readonly totals = computed(() => (this.report()?.days ?? []).reduce(
    (total, day) => ({
      bookings: total.bookings + day.bookings,
      sandboxAmount: total.sandboxAmount + day.sandboxAmount,
      simulatedAmount: total.simulatedAmount + day.simulatedAmount,
    }),
    { bookings: 0, sandboxAmount: 0, simulatedAmount: 0 },
  ));

  constructor() { afterNextRender(() => this.load(this.firstDate, this.today)); }

  protected submit(event: SubmitEvent, from: string, through: string): void {
    event.preventDefault();
    if (!this.busy()) this.load(from, through);
  }

  private load(from: string, through: string): void {
    this.busy.set(true);
    this.problem.set('');
    this.report.set(null);
    this.http.get<Report>('/api/v1/admin/reports', { params: { from, through } })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: report => { this.report.set(report); this.busy.set(false); },
        error: (response: HttpErrorResponse) => {
          this.problem.set(response.status === 400 ? 'reports.invalidDates' : 'operations.failed');
          this.busy.set(false);
        },
      });
  }
}
