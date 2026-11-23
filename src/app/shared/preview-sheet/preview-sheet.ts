import { DOCUMENT } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, contentChild, DestroyRef, ElementRef, inject, input, output, signal, viewChild } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Icon } from '../../core/icons/icon';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

@Component({
  selector: 'app-preview-sheet',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [RouterLink, Icon, TranslatePipe],
  templateUrl: './preview-sheet.html',
  styleUrl: './preview-sheet.css',
})
export class PreviewSheet {
  readonly title = input.required<string>();
  readonly photos = input.required<readonly string[]>();
  readonly detailLink = input.required<readonly string[]>();
  readonly detailLabel = input.required<string>();
  readonly dismissed = output<void>();
  private readonly dialog = viewChild.required<ElementRef<HTMLDialogElement>>('dialog');
  private readonly booking = contentChild<ElementRef<HTMLElement>>('sheetBooking');
  private readonly document = inject(DOCUMENT);
  private readonly destroy = inject(DestroyRef);
  private opener: HTMLElement | null = null;
  private drag: { pointerId: number; startY: number; startedAt: number } | null = null;
  private photoDrag: { id: number; x: number; y: number; startedAt: number; active: boolean } | null = null;
  private closeTimer?: ReturnType<typeof setTimeout>;
  protected readonly offset = signal(0);
  protected readonly dragging = signal(false);
  protected readonly imageFallback = 'assets/listing-fallback.svg';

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
      this.opener = active?.closest<HTMLElement>('.card') ?? active;
      this.dialog().nativeElement.showModal();
    });
  }

  protected close(): void {
    this.dialog().nativeElement.close();
  }

  protected closed(): void {
    this.dismissed.emit();
    this.opener?.focus({ preventScroll: true });
  }

  protected closeFromBackdrop(event: MouseEvent): void {
    if (event.target === this.dialog().nativeElement) this.close();
  }

  protected goToBooking(): void {
    const booking = this.booking()?.nativeElement;
    booking?.focus({ preventScroll: true });
    booking?.scrollIntoView({ block: 'start' });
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
