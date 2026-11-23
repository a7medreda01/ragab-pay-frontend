import { BookingForm } from '../booking-form/booking-form';
import { DOCUMENT } from '@angular/common';
import { CurrencyPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, ElementRef, inject, input, output, signal, viewChild } from '@angular/core';
import { Listing } from '../listing';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { CatalogService } from '../catalog.service';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { FavoriteToggle } from '../favorite-toggle';
import { RouterLink } from '@angular/router';
import { ListingFeatures } from '../listing-features/listing-features';
import { ListingReviews } from '../reviews/listing-reviews';
import { ListingDescription } from '../listing-detail/listing-description';
import { ListingLocation } from '../listing-detail/listing-location';
import { Icon } from '../../core/icons/icon';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  selector: 'app-listing-sheet',
  imports: [CurrencyPipe, BookingForm, TranslatePipe, FavoriteToggle, RouterLink, Icon, ListingFeatures, ListingReviews, ListingDescription, ListingLocation],
  templateUrl: './listing-sheet.html',
  styleUrl: './listing-sheet.css',
})
export class ListingSheet {
  readonly listing = input.required<Listing>();
  readonly dismissed = output<void>();
  private readonly dialog = viewChild.required<ElementRef<HTMLDialogElement>>('dialog');
  private readonly document = inject(DOCUMENT);
  private readonly catalog = inject(CatalogService);
  private readonly i18n = inject(I18nService);
  private readonly destroy = inject(DestroyRef);
  private readonly refreshed = signal<Listing | null>(null);
  protected readonly currentListing = computed(() => this.refreshed() ?? this.listing());
  private opener: HTMLElement | null = null;
  private dismissedOnce = false;
  private drag: { pointerId: number; startY: number; startedAt: number } | null = null;
  private photoDrag: { id: number; x: number; y: number; startedAt: number; active: boolean } | null = null;
  private closeTimer?: ReturnType<typeof setTimeout>;
  protected readonly offset = signal(0);
  protected readonly dragging = signal(false);
  protected readonly imageFallback = 'assets/listing-fallback.svg';

  protected readonly photos = computed(() => {
    const listing = this.currentListing();
    return [...new Set([listing.imageUrl || this.imageFallback, ...(listing.galleryUrls ?? [])])];
  });
  protected readonly photoIndex = signal(0);

  protected trackPhoto(event: Event): void {
    const track = event.currentTarget as HTMLElement;
    if (track.clientWidth) this.photoIndex.set(Math.round(track.scrollLeft / track.clientWidth));
  }

  protected movePhoto(track: HTMLElement, delta: number): void {
    const count = this.photos().length;
    const index = (this.photoIndex() + delta + count) % count;
    const reduced = this.document.defaultView?.matchMedia('(prefers-reduced-motion: reduce)').matches;
    track.scrollTo({ left: index * track.clientWidth, behavior: reduced ? 'auto' : 'smooth' });
  }

  constructor() {
    this.destroy.onDestroy(() => clearTimeout(this.closeTimer));
    afterNextRender(() => {
      const active = this.document.activeElement as HTMLElement | null;
      // Capture the actual trigger even when a browser focuses the dialog's
      // autofocus control before Angular's after-render callback runs.
      this.opener = active?.closest<HTMLElement>('.card') ?? active;
      this.dialog().nativeElement.showModal();
      this.catalog.getById(this.listing().id, this.i18n.language())
        .pipe(takeUntilDestroyed(this.destroy)).subscribe({
          next: listing => this.refreshed.set(listing),
          error: () => {},
        });
    });
  }

  protected close(): void {
    if (this.dismissedOnce) return;
    this.dismissedOnce = true;
    this.dismissed.emit();
    requestAnimationFrame(() => this.opener?.focus());
  }

  protected closed(): void {
    this.dismissed.emit();
    this.opener?.focus();
  }

  protected closeFromBackdrop(event: MouseEvent): void {
    if (event.target === this.dialog().nativeElement) this.close();
  }

  protected imageFailed(event: Event): void {
    const image = event.currentTarget as HTMLImageElement;
    image.onerror = null;
    if (!image.src.endsWith(this.imageFallback)) image.src = this.imageFallback;
  }

  protected start(event: PointerEvent): void {
    if (!event.isPrimary || event.button !== 0 || this.closeTimer !== undefined) return;
    const handle = event.currentTarget as HTMLElement;
    handle.setPointerCapture(event.pointerId);
    this.drag = { pointerId: event.pointerId, startY: event.clientY, startedAt: performance.now() };
    this.dragging.set(true);
  }

  protected move(event: PointerEvent): void {
    if (this.drag?.pointerId !== event.pointerId) return;
    this.offset.set(Math.max(0, event.clientY - this.drag.startY));
  }

  protected end(event: PointerEvent): void {
    if (this.drag?.pointerId !== event.pointerId) return;
    const deltaY = event.clientY - this.drag.startY;
    const startedAt = this.drag.startedAt;
    this.drag = null;
    this.finishDrag(deltaY, startedAt, event.type === 'pointerup');
  }

  protected startPhotoDrag(event: TouchEvent): void {
    if (event.touches.length !== 1 || this.closeTimer !== undefined) return;
    const touch = event.touches[0];
    this.photoDrag = { id: touch.identifier, x: touch.clientX, y: touch.clientY,
      startedAt: performance.now(), active: false };
  }

  protected movePhotoDrag(event: TouchEvent): void {
    const drag = this.photoDrag;
    if (!drag) return;
    const touch = event.touches[0];
    if (event.touches.length !== 1 || touch.identifier !== drag.id || !event.cancelable) {
      this.photoDrag = null;
      if (drag.active) this.finishDrag(0, drag.startedAt, false);
      return;
    }
    const horizontal = Math.abs(touch.clientX - drag.x);
    const vertical = touch.clientY - drag.y;
    if (!drag.active) {
      if (Math.max(horizontal, Math.abs(vertical)) < 8) return;
      if (vertical <= horizontal) {
        this.photoDrag = null;
        return;
      }
      drag.active = true;
      this.dragging.set(true);
    }
    event.preventDefault();
    this.offset.set(Math.max(0, vertical));
  }

  protected endPhotoDrag(event: TouchEvent): void {
    const drag = this.photoDrag;
    if (!drag) return;
    const touch = Array.from(event.changedTouches).find(point => point.identifier === drag.id);
    if (!touch) return;
    this.photoDrag = null;
    if (drag.active) this.finishDrag(touch.clientY - drag.y, drag.startedAt, event.type === 'touchend');
  }

  private finishDrag(distance: number, startedAt: number, completed: boolean): void {
    this.dragging.set(false);
    const elapsed = Math.max(performance.now() - startedAt, 1);
    if (!completed || (distance < 90 && (distance < 24 || distance / elapsed < 0.55))) {
      this.offset.set(0);
      return;
    }
    if (this.document.defaultView?.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      this.close();
      return;
    }
    this.offset.set(this.dialog().nativeElement.getBoundingClientRect().height + 24);
    this.closeTimer = setTimeout(() => this.close(), 250);
  }
}

