import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { FavoritesService } from '../core/favorites/favorites.service';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { Listing } from './listing';
import { Icon } from '../core/icons/icon';

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton, Icon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './favorites-page.html',
  styleUrls: ['./favorites-page.css', '../shared/guest-collection.css'],
})
export class FavoritesPage {
  private readonly favorites = inject(FavoritesService);
  protected readonly i18n = inject(I18nService);
  private readonly destroy = inject(DestroyRef);
  protected readonly rows = signal<Listing[]>([]);
  protected readonly offset = signal(0);
  protected readonly more = signal(false);
  protected readonly busy = signal(true);
  protected readonly failed = signal(false);
  protected readonly removing = signal('');

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset: number): void {
    this.busy.set(true);
    this.failed.set(false);
    this.favorites.list(this.i18n.language(), offset).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: items => {
        if (!items.length && offset > 0) { this.load(offset - 24); return; }
        this.rows.set(items.slice(0, 24));
        this.offset.set(offset);
        this.more.set(items.length > 24);
        this.busy.set(false);
      },
      error: () => { this.failed.set(true); this.busy.set(false); },
    });
  }

  protected async remove(id: string): Promise<void> {
    this.removing.set(id);
    this.failed.set(false);
    try { await this.favorites.set(id, false); this.load(this.offset()); }
    catch { this.failed.set(true); }
    finally { this.removing.set(''); }
  }

  protected useFallback(event: Event): void {
    const image = event.currentTarget as HTMLImageElement;
    if (!image.src.endsWith('/assets/listing-fallback.svg')) image.src = 'assets/listing-fallback.svg';
  }
}
