import { Skeleton } from '../../shared/skeleton/skeleton';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { criteria, Review } from './review-model';

@Component({
  imports: [RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './guest-review.html',
  styleUrl: './reviews.css',
})
export class GuestReview {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly bookingId = inject(ActivatedRoute).snapshot.paramMap.get('id') ?? '';
  private readonly url = '/api/v1/bookings/' + encodeURIComponent(this.bookingId) + '/review';
  protected readonly criteria = criteria;
  protected readonly scores = [1, 2, 3, 4, 5];
  protected readonly saved = signal<Review | null>(null);
  protected readonly busy = signal(true);
  protected readonly allowed = signal(false);
  protected readonly error = signal(false);

  constructor() { afterNextRender(() => this.load()); }

  protected load(): void {
    this.busy.set(true);
    this.error.set(false);
    this.http.get<{ canReview: boolean; review: Review | null }>(this.url)
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: data => { this.allowed.set(data.canReview); this.saved.set(data.review); this.busy.set(false); },
        error: () => { this.error.set(true); this.busy.set(false); },
      });
  }

  protected submit(event: SubmitEvent): void {
    event.preventDefault();
    if (this.busy() || !this.allowed()) return;
    const fields = new FormData(event.currentTarget as HTMLFormElement);
    const ratings = Object.fromEntries(this.criteria.map(key => [key, Number(fields.get(key))]));
    this.busy.set(true);
    this.error.set(false);
    this.http.post<Review>(this.url, { ...ratings, comment: fields.get('comment') })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: saved => { this.saved.set(saved); this.allowed.set(false); this.busy.set(false); },
        error: () => { this.error.set(true); this.busy.set(false); },
      });
  }
}
