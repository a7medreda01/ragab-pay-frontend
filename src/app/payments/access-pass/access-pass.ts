import { ChangeDetectionStrategy, Component, DestroyRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { from, map, switchMap } from 'rxjs';
import { AccessPass, AccessPassApi } from '../../core/bookings/access-pass-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

@Component({
  selector: 'app-access-pass',
  imports: [TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './access-pass.html',
  styleUrl: './access-pass.css',
})
export class AccessPassView {
  readonly bookingId = input.required<string>();
  private readonly api = inject(AccessPassApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly busy = signal(false);
  protected readonly error = signal(false);
  protected readonly open = signal(false);
  protected readonly pass = signal<{ data: AccessPass; qr: string } | null>(null);

  protected view(): void {
    if (this.pass()) {
      this.open.set(true);
      return;
    }
    this.busy.set(true);
    this.error.set(false);
    this.api.issue(this.bookingId()).pipe(
      switchMap(data => from(import('qrcode').then(qr => {
        const toDataURL = qr.toDataURL ?? (qr as unknown as { default?: typeof qr }).default?.toDataURL;
        if (!toDataURL) throw new Error('QR generator unavailable');
        return toDataURL(data.token, { scale: 6, margin: 4 });
      })).pipe(map(qr => ({ data, qr })))),
      takeUntilDestroyed(this.destroy),
    ).subscribe({
      next: pass => { this.pass.set(pass); this.open.set(true); this.busy.set(false); },
      error: () => { this.error.set(true); this.busy.set(false); },
    });
  }

  protected async downloadQr(): Promise<void> {
    const entry = this.pass();
    if (!entry) return;
    const response = await fetch(entry.qr);
    const blob = await response.blob();
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `access-pass-${this.bookingId()}.png`;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  protected format(value: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short',
    }).format(new Date(value));
  }
}
