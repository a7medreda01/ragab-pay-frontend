import { HttpClient } from '@angular/common/http';
import { afterNextRender, DestroyRef, inject, signal, Component } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { Icon } from '../core/icons/icon';

interface AdminQueues {
  openTickets: number;
  pendingDisputes: number;
  pendingRefunds: number;
  pendingPayouts: number;
}

@Component({ imports: [Icon, RouterLink, TranslatePipe], templateUrl: './admin.html', styleUrl: './admin.css' })
export class Admin {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  protected readonly through = new Date().toISOString().slice(0, 10);
  protected readonly from = new Date(Date.now() - 29 * 86_400_000).toISOString().slice(0, 10);
  protected readonly overview = signal<number | null>(null);
  protected readonly queues = signal<AdminQueues | null>(null);
  protected readonly failed = signal(false);

  constructor() { afterNextRender(() => this.load()); }

  protected load(): void {
    this.failed.set(false);
    this.http.get<{ days: { bookings: number }[]; queues?: AdminQueues }>('/api/v1/admin/reports', {
      params: { from: this.from, through: this.through },
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: report => {
        this.overview.set(report.days.reduce((total, day) => total + day.bookings, 0));
        if (report.queues) this.queues.set(report.queues);
      },
      error: () => this.failed.set(true),
    });
  }
}

