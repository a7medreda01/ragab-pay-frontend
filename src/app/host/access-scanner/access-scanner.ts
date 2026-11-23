import { DOCUMENT } from '@angular/common';
import { ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { AccessPassApi, CheckIn } from '../../core/bookings/access-pass-api';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

@Component({
  imports: [RouterLink, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './access-scanner.html',
  styleUrl: './access-scanner.css',
})
export class AccessScanner {
  private readonly api = inject(AccessPassApi);
  private readonly document = inject(DOCUMENT);
  private readonly destroy = inject(DestroyRef);
  protected readonly busy = signal(false);
  protected readonly status = signal('');
  protected readonly checkedIn = signal<CheckIn | null>(null);

  protected async image(event: Event): Promise<void> {
    const imageInput = event.target as HTMLInputElement;
    const file = imageInput.files?.[0];
    imageInput.value = '';
    if (!file || this.busy()) return;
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
    if (this.busy()) return;
    this.busy.set(true);
    this.scan(token);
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
