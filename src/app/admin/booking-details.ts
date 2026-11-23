import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { I18nService } from '../core/i18n/i18n.service';
import { Skeleton } from '../shared/skeleton/skeleton';

interface PriceLine { date: string; rate: number; }
interface BookingQuote { currency: string; nights: PriceLine[]; subtotal: number; serviceFee: number; total: number; discount: number; }
interface AdminBooking {
  id: string; listingId: string; listingName: string; ownerId: string | null; ownerName: string | null;
  guestId: string | null; guestName: string | null; email: string; checkIn: string; checkOut: string;
  guests: number; total: number; status: string; createdAt: string; holdExpiresAt: string | null;
  quote: BookingQuote | null; hostCommission: number | null; paymentState: string | null;
  paymentMethod: string | null; paymentAmount: number | null; transactionId: number | null;
  paidAt: string | null; checkedInAt: string | null; passRevoked: boolean; canRevokePass: boolean;
  refundState: string | null; refundAmount: number | null;
}

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './booking-details.html',
  styleUrl: './booking-details.css',
})
export class AdminBookingDetails {
  private readonly http = inject(HttpClient);
  private readonly route = inject(ActivatedRoute);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly booking = signal<AdminBooking | null>(null);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly revoking = signal(false);
  protected readonly confirmRevoke = signal(false);
  protected readonly actionError = signal(false);

  constructor() { afterNextRender(() => this.route.paramMap.pipe(takeUntilDestroyed(this.destroy)).subscribe(params => this.load(params.get('id') ?? ''))); }

  protected readonly confirmCancel = signal(false);
  protected readonly cancelling = signal(false);

  protected cancelHold(): void {
    const item = this.booking();
    if (!item || item.status !== 'Held' || !item.guestId || !this.confirmCancel() || this.cancelling()) return;
    this.cancelling.set(true);
    this.actionError.set(false);
    this.http.post<void>('/api/v1/admin/bookings/' + encodeURIComponent(item.id) + '/cancel-hold', {})
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => { this.cancelling.set(false); this.confirmCancel.set(false); this.load(item.id); },
        error: () => { this.cancelling.set(false); this.actionError.set(true); },
      });
  }

  protected load(id: string): void {
    if (!id) { this.loading.set(false); this.failed.set(true); return; }
    this.loading.set(true); this.failed.set(false); this.actionError.set(false);
    this.http.get<AdminBooking>('/api/v1/admin/bookings/' + encodeURIComponent(id)).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: item => { this.booking.set(item); this.loading.set(false); },
      error: () => { this.failed.set(true); this.loading.set(false); },
    });
  }

  protected revoke(): void {
    const item = this.booking();
    if (!item?.canRevokePass || this.revoking()) return;
    this.revoking.set(true); this.actionError.set(false);
    this.http.post<void>(`/api/v1/admin/bookings/${encodeURIComponent(item.id)}/access/revoke`, {}).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.confirmRevoke.set(false); this.load(item.id); this.revoking.set(false); },
      error: () => { this.actionError.set(true); this.revoking.set(false); },
    });
  }

  protected formatTime(value: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short',
    }).format(new Date(value));
  }

  protected get routeId(): string { return this.route.snapshot.paramMap.get('id') ?? ''; }
}
