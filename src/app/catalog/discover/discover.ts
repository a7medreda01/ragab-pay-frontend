import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe, DatePipe, DecimalPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, effect, inject, Injector, signal } from '@angular/core';
import { takeUntilDestroyed, toSignal } from '@angular/core/rxjs-interop';
import { CatalogService, ListingSearch } from '../catalog.service';
import { Listing } from '../listing';
import { ListingSheet } from '../listing-sheet/listing-sheet';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { I18nService } from '../../core/i18n/i18n.service';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { FavoriteToggle } from '../favorite-toggle';
import { Icon } from '../../core/icons/icon';
import { cairoToday, DatePicker, nextCalendarDay } from '../../core/date-picker/date-picker';
import { RegionMap } from '../region-map/region-map';
import { Experiences } from '../../experiences/experiences';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [CurrencyPipe, DatePipe, DecimalPipe, DatePicker, ListingSheet, TranslatePipe, RouterLink, FavoriteToggle, Icon, RegionMap, Experiences, Skeleton],
  templateUrl: './discover.html',
  styleUrls: ['./discover-filters.css', './discover.css', './discover.mobile.css', './discover.desktop.css', './discover-search.css'],
})
export class Discover {
  private readonly catalog = inject(CatalogService);
  private readonly i18n = inject(I18nService);
  private readonly injector = inject(Injector);
  private readonly destroyRef = inject(DestroyRef);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);
  private readonly query = toSignal(this.route.queryParamMap, { initialValue: this.route.snapshot.queryParamMap });
  private readonly listings = signal<Listing[]>([]);
  protected readonly destination = signal('');
  protected readonly experienceSearch = signal('');
  private readonly submittedSearch = signal<ListingSearch>({});
  protected readonly arrival = signal('');
  protected readonly departure = signal('');
  protected readonly guests = signal<number | null>(null);
  protected readonly page = signal(1);
  protected readonly totalPages = signal(0);
  protected readonly loadingMore = signal(false);
  protected readonly priceError = signal(false);
  protected readonly priceFilters = signal<Pick<ListingSearch, 'minimumPrice' | 'maximumPrice' | 'sort'>>({ sort: 'newest' });
  protected readonly searchExpanded = signal(false);
  protected openSearch(input: HTMLInputElement): void {
    this.searchExpanded.set(true);
    requestAnimationFrame(() => input.focus({ preventScroll: true }));
  }

  protected closeSearch(trigger?: HTMLButtonElement): void {
    if (trigger?.closest('.discovery-scrolled')) {
      const focused = trigger.ownerDocument.activeElement;
      if (focused instanceof HTMLElement && focused !== trigger && trigger.closest('.hero')?.contains(focused)) {
        focused.blur();
      }
      requestAnimationFrame(() => trigger.focus({ preventScroll: true }));
    }
    this.searchExpanded.set(false);
    this.datesOpen.set(false);
  }

  protected readonly datesOpen = signal(false);
  protected readonly dateError = signal(false);
  protected readonly today = cairoToday();
  protected readonly nextDay = nextCalendarDay;
  protected readonly locale = computed(() => this.i18n.language() === 'ar' ? 'ar-EG' : 'en-GB');
  private readonly retryCount = signal(0);
  private requestVersion = 0;
  protected readonly category = computed(() => {
    const category = this.query().get('category') ?? '';
    return this.categories.includes(category) ? category : '';
  });
  protected readonly view = computed(() => {
    const view = this.query().get('view');
    return view === 'map' || view === 'experiences' ? view : 'stays';
  });
  protected readonly selected = signal<Listing | null>(null);
  protected readonly status = signal<'loading' | 'ready' | 'error'>('loading');
  protected readonly imageFallback = 'assets/listing-fallback.svg';
  protected readonly categories = ['apartment', 'chalet', 'villa', 'corporate'];
  protected readonly shelves = computed(() => {
    if (this.priceFilters().sort !== 'newest') return [{ type: 'all', listings: this.listings() }];
    const groups = new Map<string, Listing[]>();
    for (const listing of this.listings()) {
      const group = groups.get(listing.category);
      if (group) group.push(listing);
      else groups.set(listing.category, [listing]);
    }
    return Array.from(groups, ([type, listings]) => ({ type, listings }));
  });

  constructor() {
    effect(() => { this.category(); this.page.set(1); });
    afterNextRender(() => effect(onCleanup => {
      this.retryCount();
      this.page.set(1);
      this.loadingMore.set(false);
      const requestVersion = ++this.requestVersion;
      this.status.set('loading');
      const request = this.catalog.list(this.searchFilters(1)).subscribe({
        next: response => {
          if (requestVersion !== this.requestVersion) return;
          this.listings.set(response.items);
          this.totalPages.set(response.totalPages);
          this.status.set('ready');
        },
        error: () => { if (requestVersion === this.requestVersion) this.status.set('error'); },
      });
      onCleanup(() => request.unsubscribe());
    }, { injector: this.injector }));
  }

  protected search(event: Event, trigger: HTMLButtonElement): void {
    event.preventDefault();
    const checkIn = this.arrival();
    const checkOut = this.departure();
    if (Boolean(checkIn) !== Boolean(checkOut) || (checkIn && checkOut <= checkIn)) {
      this.dateError.set(true);
      this.datesOpen.set(true);
      return;
    }
    this.dateError.set(false);
    this.closeSearch(trigger);
    if (this.view() === 'experiences') {
      this.experienceSearch.set(this.destination().trim());
      return;
    }
    this.page.set(1);
    this.submittedSearch.set({
      destination: this.destination().trim() || undefined,
      guests: this.guests() || undefined,
      checkIn: checkIn || undefined,
      checkOut: checkOut || undefined,
    });
    if (this.view() !== 'stays') {
      void this.router.navigate([], { relativeTo: this.route, queryParams: { view: null }, queryParamsHandling: 'merge' });
    }
  }

  protected setArrival(value: string): void {
    this.arrival.set(value);
    if (this.departure() <= value) this.departure.set('');
    this.dateError.set(false);
  }

  protected clearDates(): void {
    this.arrival.set('');
    this.departure.set('');
    this.dateError.set(false);
  }

  protected selectCategory(category: string): void {
    this.page.set(1);
    void this.router.navigate([], { relativeTo: this.route, queryParams: { category: category || null }, queryParamsHandling: 'merge' });
  }

  protected onShelfScroll(event: Event): void {
    const rail = event.currentTarget as HTMLElement;
    const rect = rail.getBoundingClientRect();
    const firstCard = rail.firstElementChild as HTMLElement | null;
    if (!firstCard) return;
    const cardRect = firstCard.getBoundingClientRect();
    const atLeftEnd = getComputedStyle(rail).direction === 'rtl'
      ? cardRect.right <= rect.right + 96
      : cardRect.left <= rect.left + 96;
    if (atLeftEnd) this.loadNextPage();
  }

  private loadNextPage(): void {
    if (this.loadingMore() || this.status() !== 'ready' || this.page() >= this.totalPages()) return;
    const nextPage = this.page() + 1;
    const requestVersion = this.requestVersion;
    this.loadingMore.set(true);
    this.catalog.list(this.searchFilters(nextPage)).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: response => {
        if (requestVersion !== this.requestVersion) return;
        this.listings.update(current => {
          const existing = new Set(current.map(item => item.id));
          return [...current, ...response.items.filter(item => !existing.has(item.id))];
        });
        this.page.set(nextPage);
        this.totalPages.set(response.totalPages);
        this.loadingMore.set(false);
      },
      error: () => { if (requestVersion === this.requestVersion) this.loadingMore.set(false); },
    });
  }

  private searchFilters(page: number): ListingSearch {
    return {
      ...this.submittedSearch(), ...this.priceFilters(), page,
      category: this.category() || undefined, language: this.i18n.language(),
    };
  }

  protected applyFilters(event: Event, panel: HTMLDetailsElement, toggle: HTMLElement): void {
    event.preventDefault();
    const data = new FormData(event.currentTarget as HTMLFormElement);
    const number = (key: string) => data.get(key) === '' ? undefined : Number(data.get(key));
    const minimumPrice = number('minimumPrice');
    const maximumPrice = number('maximumPrice');
    if ([minimumPrice, maximumPrice].some(value => value !== undefined && (!Number.isFinite(value) || value < 0)) ||
        (minimumPrice !== undefined && maximumPrice !== undefined && minimumPrice > maximumPrice)) {
      this.priceError.set(true);
      return;
    }
    const selected = data.get('sort');
    const sort = selected === 'price_asc' || selected === 'price_desc' ? selected : 'newest';
    this.priceError.set(false);
    this.page.set(1);
    this.priceFilters.set({ minimumPrice, maximumPrice, sort });
    panel.open = false;
    toggle.focus();
  }

  protected retry(): void { this.retryCount.update(value => value + 1); }

  protected stayUrl(id: string): string {
    return this.router.serializeUrl(this.router.createUrlTree(['/stay', id]));
  }

  protected openListing(event: MouseEvent, listing: Listing): void {
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    if (matchMedia('(max-width: 560px)').matches) this.selected.set(listing);
    else void this.router.navigate(['/stay', listing.id]).then(navigated => {
      if (navigated) window.scrollTo(0, 0);
    });
  }

  protected imageFailed(event: Event): void {
    const image = event.currentTarget as HTMLImageElement;
    if (image.src.endsWith(this.imageFallback)) return;
    image.onerror = null;
    image.src = this.imageFallback;
  }

  protected cardPhoto(url: string): string {
    if (/^\/assets\/demo-stays\/(apartment|chalet|corporate|family|villa)\.jpg$/.test(url)) return url.slice(0, -4) + '-640.jpg';
    return url || this.imageFallback;
  }
}
