import { DOCUMENT } from '@angular/common';
import { ChangeDetectionStrategy, Component, DestroyRef, ElementRef, inject, OnDestroy, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { AccessPassApi, CheckIn } from '../../core/bookings/access-pass-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';

@Component({
  imports: [Icon, RouterLink, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './access-scanner.html',
  styleUrl: './access-scanner.css',
})
export class AccessScanner implements OnDestroy {
  private readonly api = inject(AccessPassApi);
  private readonly document = inject(DOCUMENT);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  private readonly videoRef = viewChild<ElementRef<HTMLVideoElement>>('cameraVideo');

  protected readonly busy = signal(false);
  protected readonly status = signal('');
  protected readonly checkedIn = signal<CheckIn | null>(null);
  protected readonly cameraOpen = signal(false);
  protected readonly cameraError = signal(false);

  private stream: MediaStream | null = null;
  private rafId: number | null = null;

  ngOnDestroy(): void {
    this.stopCamera();
  }

  protected async toggleCamera(): Promise<void> {
    if (this.cameraOpen()) {
      this.stopCamera();
      return;
    }
    this.cameraError.set(false);
    this.status.set('');
    this.checkedIn.set(null);
    if (!navigator.mediaDevices?.getUserMedia) {
      this.cameraError.set(true);
      return;
    }
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' } });
      this.cameraOpen.set(true);
      requestAnimationFrame(() => void this.startScanLoop());
    } catch {
      this.cameraError.set(true);
      this.stopCamera();
    }
  }

  private async startScanLoop(): Promise<void> {
    const video = this.videoRef()?.nativeElement;
    if (!video || !this.stream) return;
    video.srcObject = this.stream;
    await video.play();
    const qr = await import('jsqr');
    const canvas = this.document.createElement('canvas');
    const ctx = canvas.getContext('2d');
    const tick = () => {
      if (!this.cameraOpen() || !this.stream || this.destroy.destroyed) return;
      if (video.readyState === video.HAVE_ENOUGH_DATA && ctx && video.videoWidth > 0) {
        canvas.width = video.videoWidth;
        canvas.height = video.videoHeight;
        ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
        const pixels = ctx.getImageData(0, 0, canvas.width, canvas.height);
        const decoded = qr.default(pixels.data, pixels.width, pixels.height)?.data;
        if (decoded) {
          this.stopCamera();
          this.busy.set(true);
          this.scan(decoded);
          return;
        }
      }
      this.rafId = requestAnimationFrame(tick);
    };
    this.rafId = requestAnimationFrame(tick);
  }

  protected stopCamera(): void {
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
    if (this.stream) {
      for (const track of this.stream.getTracks()) track.stop();
      this.stream = null;
    }
    this.cameraOpen.set(false);
  }

  protected async image(event: Event): Promise<void> {
    const imageInput = event.target as HTMLInputElement;
    const file = imageInput.files?.[0];
    imageInput.value = '';
    if (!file || this.busy()) return;
    this.stopCamera();
    this.checkedIn.set(null);
    this.status.set('');
    if (file.size > 8_000_000) { this.status.set('access.imageError'); return; }
    this.busy.set(true);
    try {
      const qr = await import('jsqr');
      const bitmap = await createImageBitmap(file);
      let token: string | undefined;
      try {
        const canvas = this.document.createElement('canvas');
        const scale = Math.min(1, 1600 / Math.max(bitmap.width, bitmap.height));
        canvas.width = Math.max(1, Math.round(bitmap.width * scale));
        canvas.height = Math.max(1, Math.round(bitmap.height * scale));
        const context = canvas.getContext('2d');
        if (!context) throw new Error('Cannot read QR image.');
        context.imageSmoothingEnabled = false;
        context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
        const pixels = context.getImageData(0, 0, canvas.width, canvas.height);
        token = qr.default(pixels.data, pixels.width, pixels.height)?.data;
      } finally { bitmap.close(); }
      if (!token) throw new Error('QR not found.');
      if (!this.destroy.destroyed) this.scan(token);
    } catch { this.finish('access.imageError'); }
  }

  protected submit(event: SubmitEvent, token: string): void {
    event.preventDefault();
    if (this.busy() || !token.trim()) return;
    this.stopCamera();
    this.busy.set(true);
    this.scan(token.trim());
  }

  private scan(token: string): void {
    this.checkedIn.set(null);
    this.status.set('');
    this.api.scan(token).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: receipt => { this.checkedIn.set(receipt); this.finish('access.checkedIn'); },
      error: () => this.finish('access.error'),
    });
  }

  protected revoke(id: string): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.api.revoke(id).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.checkedIn.set(null); this.finish('access.revoked'); },
      error: () => this.finish('access.error'),
    });
  }

  private finish(status: string): void { this.busy.set(false); this.status.set(status); }
}
