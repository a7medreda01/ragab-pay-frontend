import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';
import { Skeleton } from '../../shared/skeleton/skeleton';

interface HostBookingItem {
  id: string;
  listingId: string;
  listingName: string;
  checkIn: string;
  checkOut: string;
  guests: number;
  status: string;
  checkedInAt: string | null;
  passRevoked: boolean;
  canRevoke: boolean;
  acceptedByOwner: boolean;
  canAccept: boolean;
}

interface HostListingInfo {
  id: string;
  name: string;
  nameEn?: string;
  location: string;
  nightlyRate: number;
  imageUrl: string;
}

@Component({
  imports: [CurrencyPipe, Icon, RouterLink, Skeleton, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './booking-detail.html',
  styleUrl: './booking-detail.css',
})
export class HostBookingDetail {
  private readonly http = inject(HttpClient);
  private readonly route = inject(ActivatedRoute);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly booking = signal<HostBookingItem | null>(null);
  protected readonly unit = signal<HostListingInfo | null>(null);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly accepting = signal(false);
  protected readonly acceptError = signal(false);

  protected readonly nights = computed(() => {
    const item = this.booking();
    if (!item) return 0;
    const start = Date.parse(item.checkIn);
    const end = Date.parse(item.checkOut);
    if (Number.isNaN(start) || Number.isNaN(end) || end <= start) return 0;
    return Math.round((end - start) / 86_400_000);
  });

  constructor() {
    afterNextRender(() => {
      this.route.paramMap.pipe(takeUntilDestroyed(this.destroy)).subscribe(params => {
        this.load(params.get('id') ?? '');
      });
    });
  }

  protected load(id: string): void {
    if (!id) {
      this.loading.set(false);
      this.failed.set(true);
      return;
    }
    this.loading.set(true);
    this.failed.set(false);
    this.acceptError.set(false);
    this.http.get<HostBookingItem[]>('/api/v1/host/bookings', {
      params: { bookingId: id, range: 'all', language: this.i18n.language() },
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        const match = rows[0] ?? null;
        this.booking.set(match);
        this.loading.set(false);
        if (!match) {
          this.failed.set(true);
          return;
        }
        this.loadUnit(match.listingId);
      },
      error: () => {
        this.failed.set(true);
        this.loading.set(false);
      },
    });
  }

  private loadUnit(listingId: string): void {
    this.http.get<HostListingInfo[]>('/api/v1/host/listings')
      .pipe(takeUntilDestroyed(this.destroy))
      .subscribe({
        next: listings => {
          const found = listings.find(item => item.id === listingId) ?? null;
          this.unit.set(found);
        },
        error: () => {},
      });
  }

  protected accept(): void {
    const item = this.booking();
    if (!item || !item.canAccept || this.accepting()) return;
    this.accepting.set(true);
    this.acceptError.set(false);
    this.http.post<void>(`/api/v1/host/bookings/${encodeURIComponent(item.id)}/accept`, {})
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => {
          this.booking.set({ ...item, canAccept: false, acceptedByOwner: true });
          this.accepting.set(false);
        },
        error: () => {
          this.accepting.set(false);
          this.acceptError.set(true);
        },
      });
  }

  protected localTime(timestamp: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short',
    }).format(new Date(timestamp));
  }

  protected get routeId(): string {
    return this.route.snapshot.paramMap.get('id') ?? '';
  }
}
