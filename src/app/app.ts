import { ChangeDetectionStrategy, Component, computed, DestroyRef, effect, inject, Injector, signal } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { NavigationEnd, Router, RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { filter } from 'rxjs';
import { afterNextRender } from '@angular/core';
import { AuthService } from './core/auth/auth.service';
import { TranslatePipe } from './core/i18n/translate.pipe';
import { I18nService } from './core/i18n/i18n.service';
import { Icon } from './core/icons/icon';
import { NavigationArt } from './core/icons/navigation-art';
import { Notifications } from './account/notifications';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  selector: 'app-root',
  imports: [RouterLink, RouterLinkActive, RouterOutlet, TranslatePipe, Icon, NavigationArt, Notifications],
  templateUrl: './app.html',
  styleUrls: ['./app-header.css', './app.css'],
  host: {
    '[class.discovery-scrolled]': 'discoveryPage() && compactNav()',
  },
})
export class App {
  protected readonly i18n = inject(I18nService);
  protected readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly destroy = inject(DestroyRef);
  private readonly injector = inject(Injector);
  private readonly http = inject(HttpClient);
  protected readonly unreadNotifications = signal(0);
  protected readonly compactNav = signal(false);
  private readonly navigation = toSignal(this.router.events.pipe(filter(event => event instanceof NavigationEnd)));
  protected readonly discoveryPage = computed(() => {
    const path = this.navigation()?.urlAfterRedirects ?? this.router.url;
    return path.split(/[?#]/)[0] === '/';
  });

  protected readonly discoverySection = computed(() => {
    if (!this.discoveryPage()) return '';
    const path = this.navigation()?.urlAfterRedirects ?? this.router.url;
    const params = this.router.parseUrl(path).queryParams;
    return params['view'] === 'map' || params['view'] === 'experiences' ? params['view'] : params['category'] || 'all';
  });
  protected readonly exactPath = { paths: 'exact', queryParams: 'ignored', matrixParams: 'ignored', fragment: 'ignored' } as const;
  protected readonly adminMenu = signal(false);
  protected readonly notificationsModal = signal(false);

  protected openNotifications(event: Event): void {
    if (typeof window !== 'undefined' && matchMedia('(max-width: 760px)').matches) {
      event.preventDefault();
      this.notificationsModal.set(true);
    }
  }

  protected toggleAdminMenu(): void {
    if (this.adminMenu()) { this.closeAdminMenu(true); return; }
    this.adminMenu.set(true);
    requestAnimationFrame(() => document.getElementById('admin-navigation-close')?.focus());
  }

  protected keepDrawerFocus(event: Event): void {
    if (!this.adminMenu() || !(event instanceof KeyboardEvent)) return;
    const drawer = event.currentTarget as HTMLElement;
    const links = drawer.querySelectorAll<HTMLElement>('a[href], button:not([disabled])');
    const first = links.item(0);
    const last = links.item(links.length - 1);
    const boundary = event.shiftKey ? first : last;
    if (event.target === boundary) {
      event.preventDefault();
      (event.shiftKey ? last : first)?.focus();
    }
  }

  protected closeAdminMenu(restoreFocus = false): void {
    if (!this.adminMenu()) return;
    this.adminMenu.set(false);
    if (restoreFocus) requestAnimationFrame(() => document.getElementById('admin-navigation-toggle')?.focus());
  }
  protected showAdminWorkspace(): boolean {
    const path = this.router.url.split('?')[0];
    return this.auth.hasRole('Admin') && (path.startsWith('/admin') || path.startsWith('/finance') || path.startsWith('/support/desk'));
  }

  protected showHostWorkspace(): boolean {
    const path = this.router.url.split('?')[0];
    return this.auth.hasRole('Host') && path.startsWith('/host');
  }

  constructor() {
    afterNextRender(() => {
      this.i18n.restoreLanguage();
      const compactAdmin = matchMedia('(max-width: 760px)');
      const closeWideMenu = () => { if (!compactAdmin.matches) this.closeAdminMenu(); };
      compactAdmin.addEventListener('change', closeWideMenu);
      this.destroy.onDestroy(() => compactAdmin.removeEventListener('change', closeWideMenu));
      this.auth.startSessionMaintenance();
      effect(onCleanup => {
        this.unreadNotifications.set(0);
        const userId = this.auth.user()?.userId;
        if (!userId) return;
        let pending: ReturnType<typeof load> | undefined;
        let previousUnread = -1;
        const refresh = () => {
          if (document.visibilityState !== 'visible') return;
          pending?.unsubscribe();
          pending = load();
        };
        const load = () => this.http.get<{ unread: number }>('/api/v1/notifications/unread').subscribe({
          next: data => {
            if (previousUnread >= 0 && data.unread > previousUnread) this.playNotificationSound();
            previousUnread = data.unread;
            this.unreadNotifications.set(data.unread);
          },
          error: () => {},
        });
        refresh();
        const timer = setInterval(refresh, 30_000);
        document.addEventListener('visibilitychange', refresh);
        onCleanup(() => {
          clearInterval(timer);
          pending?.unsubscribe();
          document.removeEventListener('visibilitychange', refresh);
        });
      }, { injector: this.injector });
      const updateNav = () => {
        const y = window.scrollY;
        if (y > 112) this.compactNav.set(true);
        else if (y < 28) this.compactNav.set(false);
      };
      updateNav();
      window.addEventListener('scroll', updateNav, { passive: true });
      this.destroy.onDestroy(() => window.removeEventListener('scroll', updateNav));
    });
  }

  protected toggleLanguage(): void {
    this.i18n.setLanguage(this.i18n.language() === 'ar' ? 'en' : 'ar');
  }

  protected closeAccountMenuOutside(event: PointerEvent, menu: HTMLDetailsElement): void {
    if (menu.open && !event.composedPath().includes(menu)) menu.open = false;
  }

  protected async logout(): Promise<void> { await this.auth.logout(); await this.router.navigateByUrl('/'); }

  private playNotificationSound(): void {
    try {
      const Ctx = globalThis.AudioContext || (globalThis as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!Ctx) return;
      const ctx = new Ctx();
      const now = ctx.currentTime;
      const notes = [587.33, 880];
      notes.forEach((freq, idx) => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = 'sine';
        osc.frequency.setValueAtTime(freq, now + idx * 0.11);
        gain.gain.setValueAtTime(0.001, now + idx * 0.11);
        gain.gain.exponentialRampToValueAtTime(0.14, now + idx * 0.11 + 0.02);
        gain.gain.exponentialRampToValueAtTime(0.001, now + idx * 0.11 + 0.22);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(now + idx * 0.11);
        osc.stop(now + idx * 0.11 + 0.23);
      });
      setTimeout(() => void ctx.close(), 600);
    } catch { /* ignore autoplay restrictions */ }
  }
}
