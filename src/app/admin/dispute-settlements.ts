import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';

interface Award { id: string; bookingId: string; amount: number; }

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './dispute-settlements.html',
  styleUrl: './operations.css',
})
export class DisputeSettlements {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly url = '/api/v1/finance/disputes';
  protected readonly rows = signal<Award[]>([]);
  protected readonly busy = signal(true);
  protected readonly error = signal(false);
  protected readonly confirmed = signal(false);
  protected readonly offset = signal(0);
  protected readonly more = signal(false);

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset: number): void {
    this.busy.set(true);
    this.error.set(false);
    this.http.get<Award[]>(this.url, { params: { offset } }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.rows.set(rows.slice(0, 20));
        this.offset.set(offset);
        this.more.set(rows.length > 20);
        this.busy.set(false);
      },
      error: () => this.fail(),
    });
  }

  protected record(event: SubmitEvent, id: string): void {
    event.preventDefault();
    if (this.busy()) return;
    const form = new FormData(event.currentTarget as HTMLFormElement);
    this.busy.set(true);
    this.error.set(false);
    this.confirmed.set(false);
    this.http.post(this.url + '/' + id + '/settlement', {
      amount: Number(form.get('amount')), reference: form.get('reference'),
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.confirmed.set(true); this.load(0); },
      error: () => this.fail(),
    });
  }

  private fail(): void { this.error.set(true); this.busy.set(false); }
}
