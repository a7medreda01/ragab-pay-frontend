import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe, DatePipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { CheckoutActions } from '../payments/checkout-actions/checkout-actions';

interface Reservation {
  id: string; title: string; startsAt: string; attendees: number; state: string;
  total: number; expiresAt: string; paymentMethod: string | null; voucherCode: string | null;
}

@Component({
  imports: [CheckoutActions, CurrencyPipe, DatePipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './reservations.html',
  styleUrl: '../admin/operations.css',
})
export class ExperienceReservations {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly url = '/api/v1/experiences/reservations';
  protected readonly rows = signal<Reservation[]>([]);
  protected readonly error = signal(false);
  protected readonly busy = signal(true);
  protected readonly offset = signal(0);
  protected readonly more = signal(false);

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset = this.offset()): void {
    this.busy.set(true);
    this.error.set(false);
    this.http.get<Reservation[]>(this.url, { params: { offset } }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.rows.set(rows.slice(0, 20));
        this.offset.set(offset);
        this.more.set(rows.length > 20);
        this.busy.set(false);
      },
      error: () => this.fail(),
    });
  }

  protected cancel(id: string): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.error.set(false);
    this.http.post(this.url + '/' + id + '/cancel', null).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => this.load(),
      error: () => this.fail(),
    });
  }

  private fail(): void { this.error.set(true); this.busy.set(false); }
}
