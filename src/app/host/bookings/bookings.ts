import { Skeleton } from '../../shared/skeleton/skeleton';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { AccessPassApi } from '../../core/bookings/access-pass-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

interface HostBooking {
  id: string; listingId: string; listingName: string; checkIn: string; checkOut: string;
  guests: number; status: string; checkedInAt: string | null; passRevoked: boolean; canRevoke: boolean;
  acceptedByOwner: boolean; canAccept: boolean;
}

interface HostListingSummary {
  id: string;
  imageUrl?: string;
}

@Component({
  imports: [RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './bookings.html',
  styleUrl: './bookings.css',
})
export class HostBookings {
  private readonly http = inject(HttpClient);
  private readonly passes = inject(AccessPassApi);
  private readonly destroy = inject(DestroyRef);
  private readonly route = inject(ActivatedRoute);
  protected readonly admin = this.route.snapshot.data['admin'] === true;
  protected readonly pagePath = this.admin ? '/admin/bookings' : '/host/bookings';
  protected readonly listing = signal('');
  protected readonly accountId = signal('');
  protected readonly i18n = inject(I18nService);
  protected readonly range = signal(this.admin ? 'all' : 'upcoming');
  protected readonly statusFilter = signal('');
  protected readonly statuses = ['Held', 'Confirmed', 'Completed', 'Cancelled', 'Expired', 'Corporate'];
  protected readonly reference = signal('');
  protected readonly focusedBooking = signal('');
  protected readonly accepting = signal(false);
  protected readonly acceptError = signal(false);
  protected readonly ranges = ['upcoming', 'past', 'all'];
  protected readonly rows = signal<HostBooking[]>([]);
  protected readonly listingImages = signal<Record<string, string>>({});
  protected readonly offset = signal(0);
  protected readonly more = signal(false);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly selection = signal<string | null>(null);
  protected readonly revoking = signal(false);
  protected readonly revokeError = signal(false);

  constructor() {
    afterNextRender(() => {
      if (!this.admin) {
        this.http.get<HostListingSummary[]>('/api/v1/host/listings')
          .pipe(takeUntilDestroyed(this.destroy))
          .subscribe({
            next: listings => {
              const map: Record<string, string> = {};
              for (const item of listings) if (item.imageUrl) map[item.id] = item.imageUrl;
              this.listingImages.set(map);
            },
            error: () => {},
          });
      }
      this.route.queryParamMap.pipe(takeUntilDestroyed(this.destroy)).subscribe(query => {
        this.listing.set(query.get('listingId') ?? '');
        this.accountId.set(query.get('accountId') ?? '');
        this.focusedBooking.set(this.admin ? '' : query.get('bookingId') ?? '');
        this.load(0);
      });
    });
  }

  protected filter(range: string): void {
    this.range.set(range);
    this.load(0);
  }

  protected search(event: SubmitEvent, reference: string): void {
    event.preventDefault();
    this.reference.set(reference.trim());
    this.load(0);
  }

  protected load(offset: number): void {
    this.loading.set(true);
    this.failed.set(false);
    this.revokeError.set(false);
    this.selection.set(null);
    this.offset.set(offset);
    const params: Record<string, string | number> = { offset, range: this.range(), language: this.i18n.language(), listingId: this.listing() };
    if (this.focusedBooking()) params['bookingId'] = this.focusedBooking();
    if (this.admin && this.accountId()) params['accountId'] = this.accountId();
    if (this.admin && this.statusFilter()) params['status'] = this.statusFilter();
    const query = this.reference();
    const field = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(query) ? 'bookingId' : 'phone';
    this.http.get<HostBooking[]>('/api/v1' + this.pagePath, {
      params: this.admin && this.reference() ? { ...params, [field]: query } : params,
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: records => {
        this.rows.set(records.slice(0, 20)); this.more.set(records.length > 20); this.loading.set(false);
      },
      error: () => { this.failed.set(true); this.loading.set(false); },
    });
  }

  protected accept(id: string): void {
    if (this.admin || this.accepting()) return;
    this.accepting.set(true);
    this.acceptError.set(false);
    this.http.post<void>(`/api/v1/host/bookings/${encodeURIComponent(id)}/accept`, {})
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => {
          this.rows.update(rows => rows.map(row => row.id === id ? { ...row, canAccept: false, acceptedByOwner: true } : row));
          this.accepting.set(false);
        },
        error: () => { this.accepting.set(false); this.acceptError.set(true); },
      });
  }

  protected revoke(id: string): void {
    if (this.selection() !== id || this.revoking()) return;
    this.revoking.set(true);
    this.revokeError.set(false);
    const request = this.admin
      ? this.http.post<void>(`/api/v1/admin/bookings/${encodeURIComponent(id)}/access/revoke`, {})
      : this.passes.revoke(id);
    request.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => {
        this.rows.update(rows => rows.map(row => row.id === id ? { ...row, passRevoked: true, canRevoke: false } : row));
        this.selection.set(null); this.revoking.set(false);
      },
      error: () => { this.revokeError.set(true); this.revoking.set(false); },
    });
  }

  protected localTime(timestamp: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short',
    }).format(new Date(timestamp));
  }

}
