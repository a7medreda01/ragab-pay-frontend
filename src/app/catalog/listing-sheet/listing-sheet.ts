import { BookingForm } from '../booking-form/booking-form';
import { CurrencyPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, inject, input, output, signal } from '@angular/core';
import { Listing } from '../listing';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { CatalogService } from '../catalog.service';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { FavoriteToggle } from '../favorite-toggle';
import { PreviewSheet } from '../../shared/preview-sheet/preview-sheet';
import { ListingFeatures } from '../listing-features/listing-features';
import { ListingReviews } from '../reviews/listing-reviews';
import { ListingDescription } from '../listing-detail/listing-description';
import { ListingLocation } from '../listing-detail/listing-location';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  selector: 'app-listing-sheet',
  imports: [CurrencyPipe, BookingForm, TranslatePipe, FavoriteToggle, PreviewSheet, ListingFeatures, ListingReviews, ListingDescription, ListingLocation],
  templateUrl: './listing-sheet.html',
  styleUrl: './listing-sheet.css',
})
export class ListingSheet {
  readonly listing = input.required<Listing>();
  readonly dismissed = output<void>();
  private readonly catalog = inject(CatalogService);
  private readonly i18n = inject(I18nService);
  private readonly destroy = inject(DestroyRef);
  private readonly refreshed = signal<Listing | null>(null);
  protected readonly currentListing = computed(() => this.refreshed() ?? this.listing());
  protected readonly photos = computed(() => {
    const listing = this.currentListing();
    return [...new Set([listing.imageUrl || 'assets/listing-fallback.svg', ...(listing.galleryUrls ?? [])])];
  });

  constructor() {
    afterNextRender(() => {
      if (this.listing().reviewPreview) return;
      this.catalog.getById(this.listing().id, this.i18n.language())
        .pipe(takeUntilDestroyed(this.destroy)).subscribe({
          next: listing => this.refreshed.set(listing),
          error: () => {},
        });
    });
  }
}
