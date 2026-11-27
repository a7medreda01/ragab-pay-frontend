import { Skeleton } from '../../shared/skeleton/skeleton';
import { DatePipe, DecimalPipe } from '@angular/common';
import { HttpClient, HttpParams } from '@angular/common/http';
import { RouterLink } from '@angular/router';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, effect, inject, Injector, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { AuthService } from '../../core/auth/auth.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { I18nService } from '../../core/i18n/i18n.service';
import { Criterion, Review, ReviewSummary } from './review-model';
import { Icon } from '../../core/icons/icon';
import type { Listing } from '../listing';

@Component({
  selector: 'app-listing-reviews',
  imports: [DatePipe, DecimalPipe, RouterLink, TranslatePipe, Icon, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './listing-reviews.html',
  styleUrls: ['./reviews.css', './listing-reviews.css'],
})
export class ListingReviews {
  readonly listingId = input.required<string>();
  readonly presentation = input<'compact' | 'full'>('compact');
  readonly preview = input(false);
  readonly previewData = input<Listing['reviewPreview']>();
  readonly initialCriterion = input<Criterion | null>(null);
  private readonly http = inject(HttpClient);
  private readonly auth = inject(AuthService);
  private readonly injector = inject(Injector);
  private readonly destroy = inject(DestroyRef);
  private readonly i18n = inject(I18nService);
  protected readonly criteria = ['cleanliness', 'accuracy', 'checkIn', 'communication', 'location', 'value'] as const;
  protected readonly criterionIcons = {
    cleanliness: 'sparkle', accuracy: 'check', checkIn: 'key',
    communication: 'messages', location: 'map', value: 'priceTag',
  } as const;
  protected readonly stars = [5, 4, 3, 2, 1];
  protected readonly locale = computed(() => this.i18n.language() === 'ar' ? 'ar-EG' : 'en-GB');
  private readonly loadedSummary = signal<ReviewSummary | null>(null);
  protected readonly summary = computed(() => this.preview() ? this.previewData()?.summary ?? null : this.loadedSummary());
  protected readonly activeCriterion = signal<Criterion | null>(null);
  protected readonly distribution = computed(() => {
    const summary = this.summary();
    return this.stars.map(star => {
      const count = summary?.distribution.find(band => band.stars === star)?.count ?? 0;
      return { star, count };
    });
  });
  private requestVersion = 0;
  protected readonly items = signal<Review[]>([]);
  protected readonly canReply = signal(false);
  protected readonly busy = signal(true);
  protected readonly error = signal(false);
  protected readonly offset = signal(0);
  protected readonly more = signal(false);
  protected readonly visibleItems = computed(() => this.preview()
    ? this.previewData()?.items.slice(0, 10) ?? [] : this.items());
  protected readonly replying = signal(false);
  protected guestInitial(review: Review): string {
    const name = review.guestName?.trim();
    return name ? Array.from(name)[0].toLocaleUpperCase(this.locale()) : '•';
  }

  constructor() {
    afterNextRender(() => effect(() => {
      if (!this.preview()) this.load(0, this.initialCriterion(), this.listingId(), this.auth.user()?.userId);
    }, { injector: this.injector }));
  }

  protected load(offset: number, criterion = this.activeCriterion(), listing = this.listingId(), viewer = this.auth.user()?.userId,
    language = this.i18n.language()): void {
    const request = ++this.requestVersion;
    this.activeCriterion.set(criterion);
    this.busy.set(true);
    this.error.set(false);
    let params = new HttpParams().set('offset', offset).set('language', language);
    if (criterion) params = params.set('criterion', criterion);
    this.http.get<{ items: Review[]; canReply: boolean; summary?: ReviewSummary }>(this.url(listing), { params })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: data => {
          if (request !== this.requestVersion || listing !== this.listingId() || viewer !== this.auth.user()?.userId || language !== this.i18n.language()) return;
          this.loadedSummary.set(data.summary ?? null);
          this.items.set(data.items.slice(0, 10));
          this.more.set(data.items.length > 10);
          this.canReply.set(data.canReply);
          this.offset.set(offset);
          this.busy.set(false);
        },
        error: () => {
          if (request !== this.requestVersion) return;
          this.error.set(true);
          this.busy.set(false);
        },
      });
  }

  protected filter(criterion: Criterion): void {
    this.load(0, this.activeCriterion() === criterion ? null : criterion);
  }

  protected reply(event: SubmitEvent, id: string, text: string): void {
    event.preventDefault();
    if (!text.trim() || this.replying()) return;
    this.replying.set(true);
    this.error.set(false);
    this.http.post(this.url(this.listingId()) + '/' + id + '/reply', { text: text.trim() })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => { this.replying.set(false); this.load(this.offset()); },
        error: () => { this.replying.set(false); this.error.set(true); },
      });
  }

  private url(listing: string): string { return '/api/v1/listings/' + encodeURIComponent(listing) + '/reviews'; }
}
