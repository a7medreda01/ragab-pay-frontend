import { CatalogOptions } from '../catalog-options';
import { inject } from '@angular/core';
import { DecimalPipe } from '@angular/common';
import { ChangeDetectionStrategy, Component, computed, input } from '@angular/core';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';
import { Listing } from '../listing';

export const amenityIcons: Readonly<Record<string, ReturnType<Icon['name']>>> = {
  wifi: 'wifi', ac: 'climate', kitchen: 'kitchen', washer: 'washer', 'smart-tv': 'screen',
  'outdoor-seating': 'chair', parking: 'car', workspace: 'screen', 'self-check-in': 'key',
  'sea-view': 'water', 'beach-access': 'water', balcony: 'balcony', pool: 'water', garden: 'garden',
  bbq: 'grill', elevator: 'elevator', 'kids-essentials': 'person', 'city-view': 'city',
  'river-view': 'water', 'lagoon-view': 'water', 'marina-view': 'water',
};

@Component({
  selector: 'app-listing-features',
  imports: [DecimalPipe, Icon, RouterLink, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @let item = listing();
    @if (!amenitiesOnly() && ((showRating() && item.rating != null) || item.guests != null || item.bedrooms != null || item.beds != null || item.bathrooms != null)) {
      <ul class="facts">
        @if (showRating() && item.rating != null) {
          <li class="rating">
            <app-icon name="star" />
            <strong>{{ item.rating | number:'1.1-2' }}</strong>
            <span>{{ 'listing.reviewCount' | translate:{ count: item.reviewCount ?? 0 } }}</span>
          </li>
        }
        @if (item.guests != null) {
          <li><i class="bi bi-people"></i>{{ 'discover.guests' | translate:{ count: item.guests } }}</li>
        }
        @if (item.bedrooms === 0) {
          <li><app-icon name="bedroom" />{{ 'listing.studio' | translate }}</li>
        } @else if (item.bedrooms != null) {
          <li><app-icon name="bedroom" />{{ 'listing.bedrooms' | translate:{ count: item.bedrooms } }}</li>
        }
        @if (item.beds != null) { <li><app-icon name="bed" />{{ 'listing.beds' | translate:{ count: item.beds } }}</li> }
        @if (item.bathrooms != null) { <li><app-icon name="bath" />{{ 'listing.bathrooms' | translate:{ count: item.bathrooms } }}</li> }
      </ul>
    }
    @if (visibleAmenities().length) {
      <section [class.amenities-only]="amenitiesOnly()">
        @if (!amenitiesOnly()) { <h3>{{ 'listing.amenities' | translate }}</h3> }
        @for(group of settings.list('group');track group.slug){
          @if(groupItems(group.slug).length){<h4>{{settings.label(group)}}</h4><ul class="amenities">
          @for(a of groupItems(group.slug);track a.slug){<li><app-icon [name]="a.icon"/>{{settings.label(a)}}</li>}</ul>}
        }
        @if(!settings.rows().length){<ul class="amenities">@for(a of visibleAmenities();track a){<li><app-icon [name]="iconFor(a)"/>{{('amenity.'+a)|translate}}</li>}</ul>}
        @if (hasMore()) {
          <a class="more-link" [routerLink]="['/stay', item.id, 'amenities']"
            [attr.aria-label]="'detail.moreAmenities' | translate">{{ 'detail.showMore' | translate }}</a>
        }
      </section>
    } @else if (amenitiesOnly()) {
      <p>{{ 'detail.noAmenities' | translate }}</p>
    }
  `,
  styleUrl: './listing-features.css',
})
export class ListingFeatures {
  protected readonly settings = inject(CatalogOptions);
  readonly listing = input.required<Listing>();
  readonly showRating = input(true);
  readonly amenitiesOnly = input(false);
  private readonly previewLimit = 6;
  protected readonly visibleAmenities = computed(() => {
    const amenities = this.listing().amenities ?? [];
    return this.amenitiesOnly() ? amenities : amenities.slice(0, this.previewLimit);
  });
  protected readonly hasMore = computed(() => !this.amenitiesOnly() &&
    (this.listing().amenities?.length ?? 0) > this.previewLimit);

  protected groupItems(group: string) { return this.settings.list('amenity').filter(a=>a.groupSlug===group && this.visibleAmenities().includes(a.slug)); }
  protected iconFor(amenity: string): ReturnType<Icon['name']> {
    return Object.hasOwn(amenityIcons, amenity) ? amenityIcons[amenity] : 'home';
  }
}
