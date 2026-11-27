import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe, DecimalPipe, Location } from '@angular/common';
import { afterNextRender, Component, computed, effect, ElementRef, inject, Injector, signal, viewChild } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { ActivatedRoute, Router } from '@angular/router';
import { CatalogService } from '../catalog.service';
import { Listing, listingDisplayPrice } from '../listing';
import { BookingForm } from '../booking-form/booking-form';
import { FavoriteToggle } from '../favorite-toggle';
import { ListingReviews } from '../reviews/listing-reviews';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';
import { ListingFeatures } from '../listing-features/listing-features';
import { ListingDescription } from './listing-description';
import { ListingLocation } from './listing-location';

@Component({ imports: [CurrencyPipe, DecimalPipe, BookingForm, FavoriteToggle, ListingReviews, TranslatePipe, Icon, ListingFeatures, ListingDescription, ListingLocation, Skeleton],
  templateUrl: './listing-detail.html', styleUrls: ['./listing-detail.css', './listing-gallery.css'] })
export class ListingDetail {
  private readonly location = inject(Location);
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);
  private readonly catalog = inject(CatalogService);
  private readonly injector = inject(Injector);
  private readonly params = toSignal(this.route.paramMap, { initialValue: this.route.snapshot.paramMap });
  protected readonly i18n = inject(I18nService);
  protected priceOf(item: Listing) { return listingDisplayPrice(item, this.i18n.language() === 'ar'); }
  protected readonly listing = signal<Listing | null>(null);
  protected readonly error = signal(false);
  protected readonly imageFallback = '/assets/listing-fallback.svg';
  private readonly gallery = viewChild<ElementRef<HTMLDialogElement>>('gallery');
  protected readonly photoIndex = signal(0);
  protected readonly galleryOpen = signal(false);
  protected readonly shareStatus = signal('');
  protected readonly locale = computed(() => this.i18n.language() === 'ar' ? 'ar-EG' : 'en-GB');
  protected readonly photos = computed(() => {
    const listing = this.listing();
    if (!listing) return [];
    const cover = listing.imageUrl || this.imageFallback;
    return [...new Set([cover, ...(listing.galleryUrls ?? [])])];
  });
  constructor() {
    afterNextRender(() => window.scrollTo(0, 0));
    afterNextRender(() => effect(onCleanup => {
      const id = this.params().get('id');
      const language = this.i18n.language();
      this.listing.set(null);
      this.error.set(!id);
      if (!id) return;
      const request = this.catalog.getById(id, language).subscribe({
        next: item => this.listing.set(item),
        error: () => this.error.set(true),
      });
      onCleanup(() => request.unsubscribe());
    }, { injector: this.injector }));
  }
  protected goBack(event: MouseEvent): void {
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    if (this.router.lastSuccessfulNavigation?.previousNavigation?.finalUrl) this.location.back();
    else void this.router.navigateByUrl('/');
  }

  protected photoSrcSet(photo: string): string | null {
    return /^\/assets\/demo-stays\/(apartment|chalet|corporate|family|villa)\.jpg$/.test(photo)
      ? `${photo.replace('.jpg', '-640.jpg')} 640w, ${photo} 1536w` : null;
  }
  protected imageFailed(event: Event): void {
    const image = event.currentTarget as HTMLImageElement;
    image.removeAttribute('srcset');
    if (!image.src.endsWith(this.imageFallback)) image.src = this.imageFallback;
  }

  protected sectionUrl(fragment: string): string {
    return this.router.serializeUrl(this.router.createUrlTree([], { relativeTo: this.route, fragment }));
  }

  protected openGallery(index: number): void {
    this.photoIndex.set(index);
    this.gallery()?.nativeElement.showModal();
    this.galleryOpen.set(true);
  }

  protected closeGallery(): void { this.gallery()?.nativeElement.close(); }

  protected movePhoto(step: number): void {
    const count = this.photos().length;
    if (count) this.photoIndex.update(index => (index + step + count) % count);
  }

  protected galleryKeys(event: KeyboardEvent): void {
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
    event.preventDefault();
    const forward = this.i18n.direction() === 'rtl' ? 'ArrowLeft' : 'ArrowRight';
    this.movePhoto(event.key === forward ? 1 : -1);
  }

  protected async share(): Promise<void> {
    this.shareStatus.set('');
    try {
      await navigator.clipboard.writeText(location.href.split('#')[0]);
      this.shareStatus.set('detail.linkCopied');
    } catch {
      this.shareStatus.set('detail.copyFailed');
    }
  }
}
