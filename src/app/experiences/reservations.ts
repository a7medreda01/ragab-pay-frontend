import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { Icon } from '../core/icons/icon';
import { CheckoutActions } from '../payments/checkout-actions/checkout-actions';

interface Reservation {
  id: string;
  experienceId: string;
  title: string;
  startsAt: string;
  attendees: number;
  state: string;
  total: number;
  expiresAt: string;
  paymentMethod: string | null;
  voucherCode: string | null;
}

@Component({
  imports: [CheckoutActions, CurrencyPipe, RouterLink, TranslatePipe, Skeleton, Icon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './reservations.html',
  styleUrl: './reservations.css',
})
export class ExperienceReservations {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly ar = computed(() => this.i18n.language() === 'ar');
  private readonly url = '/api/v1/experiences/reservations';

  protected readonly rows = signal<Reservation[]>([]);
  protected readonly error = signal(false);
  protected readonly busy = signal(true);
  protected readonly offset = signal(0);
  protected readonly more = signal(false);
  protected readonly copiedId = signal('');
  protected readonly qrModal = signal<{ row: Reservation; dataUrl: string } | null>(null);

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset = this.offset()): void {
    this.busy.set(true);
    this.error.set(false);
    this.http.get<Reservation[]>(this.url, { params: { offset } }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.rows.set(rows.slice(0, 20));
        this.offset.set(offset);
        this.more.set(rows.length > 20);
        this.busy.set(false);
      },
      error: () => this.fail(),
    });
  }

  protected cancel(id: string): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.error.set(false);
    this.http.post(this.url + '/' + id + '/cancel', null).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => this.load(),
      error: () => this.fail(),
    });
  }

  protected formatCairo(iso: string): string {
    try {
      return new Intl.DateTimeFormat(this.ar() ? 'ar-EG' : 'en-EG', {
        timeZone: 'Africa/Cairo',
        dateStyle: 'medium',
        timeStyle: 'short',
      }).format(new Date(iso));
    } catch {
      return iso;
    }
  }

  protected async copyCode(id: string, code: string): Promise<void> {
    try {
      await navigator.clipboard.writeText(code);
      this.copiedId.set(id);
      setTimeout(() => {
        if (this.copiedId() === id) this.copiedId.set('');
      }, 2200);
    } catch { /* ignore */ }
  }

  protected async openQr(row: Reservation): Promise<void> {
    if (!row.voucherCode) return;
    try {
      const qr = await import('qrcode');
      const toDataURL = qr.toDataURL ?? (qr as unknown as { default?: typeof qr }).default?.toDataURL;
      if (!toDataURL) return;
      const dataUrl = await toDataURL(row.voucherCode, { scale: 6, margin: 3 });
      this.qrModal.set({ row, dataUrl });
    } catch { /* ignore */ }
  }

  protected async downloadQr(): Promise<void> {
    const active = this.qrModal();
    if (!active) return;
    const response = await fetch(active.dataUrl);
    const blob = await response.blob();
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `service-pass-${active.row.id.slice(0, 8)}.png`;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  private fail(): void { this.error.set(true); this.busy.set(false); }
}
