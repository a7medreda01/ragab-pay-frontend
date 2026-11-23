import { ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { Router, RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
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
  styleUrl: './app.css',
})
export class App {
  protected readonly i18n = inject(I18nService);
  protected readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly destroy = inject(DestroyRef);
  protected readonly compactNav = signal(false);
  protected readonly exactPath = { paths: 'exact', queryParams: 'ignored', matrixParams: 'ignored', fragment: 'ignored' } as const;
  protected readonly exactFilters = { ...this.exactPath, queryParams: 'exact' } as const;
  protected readonly adminMenu = signal(false);
  protected isAdminPath(): boolean { return this.auth.hasRole('Admin') && /^\/admin(?:[/?#]|$)/.test(this.router.url); }
  protected showAdminWorkspace(): boolean {
    const path = this.router.url.split('?')[0];
    return this.auth.hasRole('Admin') && (path.startsWith('/admin') || path.startsWith('/finance') || path.startsWith('/support/desk'));
  }

  constructor() {
    afterNextRender(() => {
      this.i18n.refresh();
      if (this.auth.hasSessionHint()) void this.auth.ensureSession();
      const updateNav = () => {
        const y = window.scrollY;
        if (y > 80) this.compactNav.set(true);
        else if (y < 32) this.compactNav.set(false);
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
