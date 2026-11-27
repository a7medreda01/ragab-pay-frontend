import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { ChangeDetectionStrategy, Component, afterNextRender, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { forkJoin, of } from 'rxjs';
import { catchError } from 'rxjs/operators';
import { AuthService } from '../core/auth/auth.service';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { Icon } from '../core/icons/icon';

@Component({
  imports: [RouterLink, TranslatePipe, Icon, CurrencyPipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <main class="workspace">
      <header>
        <app-icon name="home" />
        <h1>{{ 'owner.dashboard' | translate }}</h1>
        <p>{{ 'account.welcome' | translate:{name:auth.user()?.firstName ?? ''} }}</p>
      </header>

      @if (kpis(); as k) {
        <section class="host-kpis" [attr.aria-label]="ar ? 'ملخص الأداء' : 'Performance summary'">
          <a class="kpi-card" routerLink="/host/earnings">
            <small>{{ 'earnings.released' | translate }}</small>
            <strong>{{ k.released | currency:'EGP':('currency.symbol' | translate):'1.0-0' }}</strong>
          </a>
          <a class="kpi-card" routerLink="/host/earnings">
            <small>{{ 'earnings.held' | translate }}</small>
            <strong>{{ k.held | currency:'EGP':('currency.symbol' | translate):'1.0-0' }}</strong>
          </a>
          <a class="kpi-card" routerLink="/host/listings">
            <small>{{ ar ? 'الوحدات المنشورة' : 'Published listings' }}</small>
            <strong>{{ k.published }} / {{ k.totalListings }}</strong>
          </a>
          <a class="kpi-card" [class.kpi-alert]="k.pendingAccept > 0" routerLink="/host/bookings">
            <small>{{ ar ? 'حجوزات بانتظار الموافقة' : 'Pending acceptance' }}</small>
            <strong>{{ k.pendingAccept }}</strong>
          </a>
        </section>
      }

      <nav class="workspace-grid" [attr.aria-label]="'owner.dashboard' | translate">
        @for (link of links; track link.path) {
          <a [routerLink]="link.path">
            <app-icon [name]="link.icon" />
            <span><strong>{{ link.title | translate }}</strong><small>{{ link.hint | translate }}</small></span>
          </a>
        }
      </nav>
    </main>
  `,
  styles: [`
    .workspace { width:min(100% - 32px, 1080px); margin:20px auto 48px; }
    header { padding:clamp(20px,5vw,34px); border-radius:22px; background:linear-gradient(135deg,#0d3550,#1b5e73); color:white; }
    header app-icon { font-size:1.5rem; }
    h1 { margin:8px 0; font-size:clamp(1.4rem,4vw,2rem); }
    p { margin:0; }
    .host-kpis { display:grid; grid-template-columns:repeat(auto-fit,minmax(min(100%,180px),1fr)); gap:12px; margin-block:16px; }
    .kpi-card { display:grid; gap:6px; padding:16px; border:1px solid var(--line); border-radius:16px; background:var(--surface); text-decoration:none; color:var(--ink); transition:border-color .15s,transform .15s; }
    .kpi-card:hover { border-color:var(--blue); transform:translateY(-2px); }
    .kpi-card small { color:var(--muted); font-size:.82rem; font-weight:600; }
    .kpi-card strong { font-size:1.45rem; color:var(--navy); }
    .kpi-alert { border-color:#f0b429; background:#fffaf0; }
    .kpi-alert strong { color:#9a5400; }
    .workspace-grid { display:grid; grid-template-columns:repeat(auto-fit,minmax(min(100%,245px),1fr)); gap:12px; margin-block-start:16px; }
    nav a { display:flex; align-items:center; gap:12px; min-height:82px; padding:14px; border:1px solid var(--line); border-radius:16px; color:var(--ink); text-decoration:none; background:var(--surface); }
    nav a app-icon { flex:none; padding:10px; border-radius:10px; background:var(--surface-subtle); color:var(--blue); }
    nav a span { display:grid; gap:4px; }
    small { color:var(--muted); }
    nav a:hover, nav a:focus-visible { border-color:var(--blue); }
  `],
})
export class HostDashboard {
  protected readonly auth = inject(AuthService);
  private readonly http = inject(HttpClient);
  private readonly i18n = inject(I18nService);
  protected get ar() { return this.i18n.language() === 'ar'; }
  protected readonly kpis = signal<{ held: number; released: number; totalListings: number; published: number; pendingAccept: number } | null>(null);

  protected readonly links = [
    { path: '/host/listings', icon: 'home', title: 'owner.listings', hint: 'owner.listingsHint' },
    { path: '/host/bookings', icon: 'calendar', title: 'hostBookings.title', hint: 'owner.bookingsHint' },
    { path: '/host/earnings', icon: 'trips', title: 'earnings.title', hint: 'owner.earningsHint' },
    { path: '/account/notifications', icon: 'messages', title: 'notice.title', hint: 'owner.notificationsHint' },
    { path: '/host/experiences', icon: 'star', title: 'experience.host', hint: 'owner.experiencesHint' },
    { path: '/host/check-in', icon: 'ticket', title: 'access.scan', hint: 'owner.checkInHint' },
  ] as const;

  constructor() {
    afterNextRender(() => {
      forkJoin({
        earnings: this.http.get<{ held: number; released: number }[]>('/api/v1/host/earnings').pipe(catchError(() => of([]))),
        listings: this.http.get<{ status: string }[]>('/api/v1/host/listings').pipe(catchError(() => of([]))),
        bookings: this.http.get<{ canAccept?: boolean }[]>('/api/v1/host/bookings').pipe(catchError(() => of([]))),
      }).subscribe(({ earnings, listings, bookings }) => {
        const held = earnings.reduce((s, r) => s + (r.held ?? 0), 0);
        const released = earnings.reduce((s, r) => s + (r.released ?? 0), 0);
        const published = listings.filter(l => l.status === 'Published').length;
        const pendingAccept = bookings.filter(b => b.canAccept).length;
        this.kpis.set({ held, released, totalListings: listings.length, published, pendingAccept });
      });
    });
  }
}
