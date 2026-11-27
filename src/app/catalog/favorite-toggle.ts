import { ChangeDetectionStrategy, Component, inject, input, signal } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { AuthService } from '../core/auth/auth.service';
import { FavoritesService } from '../core/favorites/favorites.service';
import { Icon } from '../core/icons/icon';
import { TranslatePipe } from '../core/i18n/translate.pipe';

@Component({
  selector: 'app-favorite-toggle',
  imports: [Icon, RouterLink, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @if (auth.user()) {
      <button type="button" [attr.aria-label]="'favorites.toggle' | translate"
        [attr.aria-pressed]="favorites.has(listingId())" [disabled]="favorites.isPending(listingId())" (click)="toggle()">
        <app-icon name="heart" [class.filled]="favorites.has(listingId())" />
      </button>
      @if (failed()) { <span class="visually-hidden" role="alert">{{ 'state.error' | translate }}</span> }
    } @else {
      <a routerLink="/account/login" [queryParams]="{ returnUrl: router.url }" [attr.aria-label]="'favorites.login' | translate">
        <app-icon name="heart" />
      </a>
    }
  `,
  styles: [`
    a,button { display: inline-grid; place-items: center; min-width: 44px; min-height: 44px; padding: 0; border: 1px solid var(--line); border-radius: 50%; background: var(--surface); color: var(--blue); font-size: 1.12rem; }
    button[aria-pressed=true] { color: #9b2447; }
    :host(.detail-favorite) :is(a,button) { background: var(--glass-surface); font-size: 1.05rem; }
    :host(.save-control) a, :host(.save-control) button {
      width: 44px; height: 44px; min-width: 44px; min-height: 44px;
      border: 0; background: transparent; color: #fff; text-decoration: none;
    }
    :host(.save-control) app-icon { padding: 0; border-radius: 0; background: transparent; filter: drop-shadow(0 1px 2px #000b); }
    :host(.save-control) button[aria-pressed=true] { color: #ff6684; }
    :host(.save-control) a:focus-visible, :host(.save-control) button:focus-visible { outline: 2px solid #fff; outline-offset: -4px; border-radius: 50%; }
  `],
})
export class FavoriteToggle {
  readonly listingId = input.required<string>();
  protected readonly auth = inject(AuthService);
  protected readonly favorites = inject(FavoritesService);
  protected readonly router = inject(Router);
  protected readonly failed = signal(false);

  protected async toggle(): Promise<void> {
    this.failed.set(false);
    try { await this.favorites.set(this.listingId(), !this.favorites.has(this.listingId())); }
    catch { this.failed.set(true); }
  }
}
