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
  private readonly i18n = inject(I18nService);
  protected readonly busy = signal(false);
  protected readonly error = signal(false);
  protected readonly pass = signal<{ data: AccessPass; qr: string } | null>(null);

  protected view(): void {
    this.busy.set(true);
    this.error.set(false);
    this.api.issue(this.bookingId()).pipe(
      switchMap(data => from(import('qrcode').then(qr => qr.toDataURL(data.token, { scale: 6, margin: 4 })))
        .pipe(map(qr => ({ data, qr })))),
      takeUntilDestroyed(this.destroy),
    ).subscribe({
      next: pass => { this.pass.set(pass); this.busy.set(false); },
      error: () => { this.error.set(true); this.busy.set(false); },
    });
  }

  protected format(value: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short',
    }).format(new Date(value));
  }
}
