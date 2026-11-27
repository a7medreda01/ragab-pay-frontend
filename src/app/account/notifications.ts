import { Skeleton } from '../shared/skeleton/skeleton';
import { DatePipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, ElementRef, inject, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Router, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';

interface Notice { id: number; kind: string; reference: string; createdAt: string; readAt: string | null; }
interface Inbox { items: Notice[]; more: boolean; unread: number; }

@Component({
  selector: 'app-notifications',
  imports: [DatePipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './notifications.html',
  styleUrl: './notifications.css',
})
export class Notifications {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly router = inject(Router);
  private readonly sentinel = viewChild<ElementRef<HTMLElement>>('sentinel');
  private readonly url = '/api/v1/notifications';
  private observer?: IntersectionObserver;

  protected readonly adminView = this.router.url.startsWith('/admin');
  protected readonly items = signal<Notice[]>([]);
  protected readonly unread = signal(0);
  protected readonly busy = signal(true);
  protected readonly loadingMore = signal(false);
  protected readonly failed = signal(false);
  protected readonly more = signal(false);

  constructor() {
    afterNextRender(() => {
      this.load();
      this.setupObserver();
    });
    this.destroy.onDestroy(() => this.observer?.disconnect());
  }

  private setupObserver(): void {
    if (typeof IntersectionObserver === 'undefined') return;
    this.observer = new IntersectionObserver(entries => {
      if (entries.some(e => e.isIntersecting) && this.more() && !this.busy() && !this.loadingMore()) {
        this.load(true);
      }
    }, { rootMargin: '140px' });
    const el = this.sentinel()?.nativeElement;
    if (el) this.observer.observe(el);
  }

  protected load(more = false): void {
    if (more) this.loadingMore.set(true);
    else this.busy.set(true);
    this.failed.set(false);
    const before = more ? this.items().at(-1)?.id : undefined;
    this.http.get<Inbox>(this.url, { params: before === undefined ? {} : { before } })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: result => {
          this.items.set(more ? [...this.items(), ...result.items] : result.items);
          this.unread.set(result.unread);
          this.more.set(result.more);
          this.busy.set(false);
          this.loadingMore.set(false);
          const el = this.sentinel()?.nativeElement;
          if (el && this.observer) {
            this.observer.unobserve(el);
            this.observer.observe(el);
          }
        },
        error: () => {
          this.failed.set(true);
          this.busy.set(false);
          this.loadingMore.set(false);
        },
      });
  }

  protected mark(id?: number): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.failed.set(false);
    this.http.post(this.url + '/read', null, { params: id === undefined ? {} : { id } })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => this.load(),
        error: () => { this.failed.set(true); this.busy.set(false); },
      });
  }

  protected destination(item: Notice): string[] {
    if (item.kind === 'AccountWelcome') return ['/account'];
    if (item.kind === 'ListingPendingReview') return ['/admin/listings'];
    if (item.kind === 'ServiceSubmitted') return ['/admin/experiences'];
    if (item.kind === 'PayoutRequested') return ['/finance/payouts'];
    if (item.kind === 'PayoutApproved' || item.kind === 'PayoutRejected') return ['/host/earnings'];
    if (item.kind === 'KycSubmitted') return ['/admin/kyc'];
    if (item.kind === 'KycApproved' || item.kind === 'KycRejected') return ['/account/verification'];
    if (item.kind === 'ListingPublished' || item.kind === 'ListingPaused') return ['/host/listings', item.reference];
    if (item.kind === 'HostBookingNew') return ['/host/bookings'];
    if (item.kind.startsWith('Offer')) return ['/offers', item.reference];
    if (item.kind === 'DisputeFiled' || item.kind === 'DisputeDecisionForRespondent') return ['/support/disputes'];
    if (item.kind.includes('Support') || item.kind.includes('Dispute')) return ['/support'];
    if (item.kind === 'ExperiencePaid') return ['/experiences/reservations'];
    return ['/trips'];
  }

  protected params(item: Notice): Record<string, string> {
    if (['HostBookingNew', 'HostBookingAccepted', 'BookingPaid'].includes(item.kind)) return { bookingId: item.reference };
    return item.kind === 'SupportReply' || item.kind === 'DisputeDecision' || item.kind === 'DisputeResponse' || item.kind === 'DisputeSettled'
      ? { ticket: item.reference }
      : {};
  }

  protected markOpened(item: Notice): void {
    if (item.readAt) return;
    this.http.post(this.url + '/read', null, { params: { id: item.id } }).subscribe({ error: () => {} });
  }
}
