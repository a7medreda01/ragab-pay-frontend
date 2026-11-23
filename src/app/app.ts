import { ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { NavigationEnd, Router, RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { filter } from 'rxjs';
import { afterNextRender } from '@angular/core';
import { AuthService } from './core/auth/auth.service';
import { TranslatePipe } from './core/i18n/translate.pipe';
import { I18nService } from './core/i18n/i18n.service';
import { Icon } from './core/icons/icon';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  selector: 'app-root',
  imports: [RouterLink, RouterLinkActive, RouterOutlet, TranslatePipe, Icon],
  templateUrl: './app.html',
  styleUrls: ['./app.css', './app-discovery.css'],
  host: {
    '[class.discovery-shell]': 'discoveryPage()',
    '[class.discovery-scrolled]': 'discoveryPage() && compactNav()',
    '[class.discovery-nav-small]': 'discoveryPage() && compactNav() && !navExpanded()',
  },
})
export class App {
  protected readonly i18n = inject(I18nService);
  protected readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly destroy = inject(DestroyRef);
  protected readonly compactNav = signal(false);
  protected readonly navExpanded = signal(false);
  private readonly navigation = toSignal(this.router.events.pipe(filter(event => event instanceof NavigationEnd)));
  protected readonly discoveryPage = computed(() => {
    const path = this.navigation()?.urlAfterRedirects ?? this.router.url;
    return path.split(/[?#]/)[0] === '/';
  });

  protected toggleDiscoveryNav(): void { this.navExpanded.update(open => !open); }
  protected readonly exactPath = { paths: 'exact', queryParams: 'ignored', matrixParams: 'ignored', fragment: 'ignored' } as const;
  protected readonly exactFilters = { ...this.exactPath, queryParams: 'exact' } as const;
  protected readonly adminMenu = signal(false);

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

  constructor() {
    afterNextRender(() => {
      this.i18n.refresh();
      const compactAdmin = matchMedia('(max-width: 760px)');
      const closeWideMenu = () => { if (!compactAdmin.matches) this.closeAdminMenu(); };
      compactAdmin.addEventListener('change', closeWideMenu);
      this.destroy.onDestroy(() => compactAdmin.removeEventListener('change', closeWideMenu));
      if (this.auth.hasSessionHint()) void this.auth.ensureSession();
      const updateNav = () => {
        const y = window.scrollY;
        if (y > 80) this.compactNav.set(true);
        else if (y < 32) { this.compactNav.set(false); this.navExpanded.set(false); }
      };
      updateNav();
      window.addEventListener('scroll', updateNav, { passive: true });
      this.destroy.onDestroy(() => window.removeEventListener('scroll', updateNav));
    });
  }

  protected toggleLanguage(): void {
    this.i18n.setLanguage(this.i18n.language() === 'ar' ? 'en' : 'ar');
  }

  protected async logout(): Promise<void> { await this.auth.logout(); await this.router.navigateByUrl('/'); }
}
