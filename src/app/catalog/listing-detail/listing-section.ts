import { Skeleton } from '../../shared/skeleton/skeleton';
import { afterNextRender, Component, computed, effect, inject, Injector, signal } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { Icon } from '../../core/icons/icon';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { CatalogService } from '../catalog.service';
import { ListingFeatures } from '../listing-features/listing-features';
import { Listing } from '../listing';
import { ListingReviews } from '../reviews/listing-reviews';
import { criteria } from '../reviews/review-model';
import { ListingDescription } from './listing-description';

type StaySection = 'amenities' | 'about' | 'reviews';

@Component({
  imports: [Icon, RouterLink, TranslatePipe, ListingFeatures, ListingDescription, ListingReviews, Skeleton],
  template: `
    <main [class.wide]="section === 'reviews'">
      <a class="back" [routerLink]="['/stay', id()]"><app-icon name="back" />{{ 'detail.backToStay' | translate }}</a>
      @if (listing(); as item) {
        <h1>{{ headings[section] | translate }}</h1>
        <p class="listing-name">{{ item.name }}</p>
        @switch (section) {
          @case ('amenities') { <app-listing-features [listing]="item" [amenitiesOnly]="true" /> }
          @case ('about') { <app-listing-description [listing]="item" [showAll]="true" /> }
          @case ('reviews') {
            <app-listing-reviews presentation="full" [listingId]="item.id" [initialCriterion]="initialCriterion()" />
          }
        }
      } @else if (error()) {
        <p role="alert">{{ 'detail.unavailable' | translate }}</p>
      } @else {
        <app-skeleton variant="detail" [label]="'state.loading' | translate" />
      }
    </main>
  `,
  styles: [`
    :host { display: block; background: var(--surface); min-block-size: 65vh; }
    main { width: min(100% - 36px, 760px); margin: auto; padding-block: 18px 48px; }
    main.wide { width: min(100% - 36px, 1200px); }
    h1 { font-size: clamp(1.5rem, 3vw, 2.15rem); margin-block: 10px 0; }
    .listing-name { color: var(--muted); margin-block: 7px 24px; }
    .back { display: inline-flex; align-items: center; gap: 7px; min-height: 44px; }
    .back:dir(rtl) app-icon { transform: scaleX(-1); }
  `],
})
export class ListingSection {
  private readonly route = inject(ActivatedRoute);
  private readonly catalog = inject(CatalogService);
  private readonly i18n = inject(I18nService);
  private readonly injector = inject(Injector);
  private readonly params = toSignal(this.route.paramMap, { initialValue: this.route.snapshot.paramMap });
  private readonly query = toSignal(this.route.queryParamMap, { initialValue: this.route.snapshot.queryParamMap });
  protected readonly id = computed(() => this.params().get('id') ?? '');
  protected readonly section = this.route.snapshot.data['section'] as StaySection;
  protected readonly headings = { amenities: 'listing.amenities', about: 'detail.about', reviews: 'reviews.title' };
  protected readonly initialCriterion = computed(() =>
    criteria.find(criterion => criterion === this.query().get('criterion')) ?? null);
  protected readonly listing = signal<Listing | null>(null);
  protected readonly error = signal(false);

  constructor() {
    afterNextRender(() => {
      window.scrollTo(0, 0);
      effect(onCleanup => {
        const id = this.id();
        const language = this.i18n.language();
        this.listing.set(null);
        this.error.set(!id);
        if (!id) return;
        const request = this.catalog.getById(id, language, false).subscribe({
          next: listing => this.listing.set(listing),
          error: () => this.error.set(true),
        });
        onCleanup(() => request.unsubscribe());
      }, { injector: this.injector });
    });
  }
}
