import { ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { NavigationEnd, Router, RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { filter } from 'rxjs';
import { afterNextRender } from '@angular/core';
import { AuthService } from './core/auth/auth.service';
import { TranslatePipe } from './core/i18n/translate.pipe';
import { I18nService } from './core/i18n/i18n.service';
import { Icon } from './core/icons/icon';
import { NavigationArt } from './core/icons/navigation-art';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  selector: 'app-root',
  imports: [RouterLink, RouterLinkActive, RouterOutlet, TranslatePipe, Icon, NavigationArt],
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
      this.i18n.restoreLanguage();
      const compactAdmin = matchMedia('(max-width: 760px)');
      const closeWideMenu = () => { if (!compactAdmin.matches) this.closeAdminMenu(); };
      compactAdmin.addEventListener('change', closeWideMenu);
      this.destroy.onDestroy(() => compactAdmin.removeEventListener('change', closeWideMenu));
      if (this.auth.hasSessionHint()) void this.auth.ensureSession();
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

  protected async logout(): Promise<void> { await this.auth.logout(); await this.router.navigateByUrl('/'); }
}
