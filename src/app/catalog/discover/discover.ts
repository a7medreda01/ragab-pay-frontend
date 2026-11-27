import { CatalogOptions } from '../catalog-options';
import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe, DatePipe, DecimalPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, effect, ElementRef, inject, Injector, signal, viewChildren } from '@angular/core';
import { takeUntilDestroyed, toSignal } from '@angular/core/rxjs-interop';
import { CatalogService, ListingSearch } from '../catalog.service';
import { Listing, listingDisplayPrice } from '../listing';
import { ListingSheet } from '../listing-sheet/listing-sheet';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { I18nService } from '../../core/i18n/i18n.service';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { FavoriteToggle } from '../favorite-toggle';
import { Icon } from '../../core/icons/icon';
import { cairoToday, DatePicker, nextCalendarDay } from '../../core/date-picker/date-picker';
import { RegionMap } from '../region-map/region-map';
import { Experiences } from '../../experiences/experiences';
import { forkJoin, map } from 'rxjs';

@Component({
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [CurrencyPipe, DatePipe, DecimalPipe, DatePicker, ListingSheet, TranslatePipe, RouterLink, FavoriteToggle, Icon, RegionMap, Experiences, Skeleton],
  templateUrl: './discover.html',
  styleUrls: ['./discover-filters.css', './discover.css', './discover.mobile.css', './discover.desktop.css', './discover-search.css'],
})
export class Discover {
  protected readonly settings = inject(CatalogOptions);
  protected priceOf(item: Listing) { return listingDisplayPrice(item, this.i18n.language() === 'ar'); }
  private readonly catalog = inject(CatalogService);
  protected readonly i18n = inject(I18nService);
  private readonly injector = inject(Injector);
  private readonly destroyRef = inject(DestroyRef);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);
  private readonly query = toSignal(this.route.queryParamMap, { initialValue: this.route.snapshot.queryParamMap });
  private readonly listings = signal<Listing[]>([]);
  protected readonly destination = signal('');
  protected readonly experienceSearch = signal('');
  protected readonly experienceCategory = signal('all');
  protected readonly cityDropdownOpen = signal(false);
  protected readonly catDropdownOpen = signal(false);
  protected readonly citySuggestions = computed(() => {
    const cities = this.settings.list('city');
    const q = this.normalizeCity(this.destination());
    const items = cities.map((c) => ({
      slug: c.slug,
      label: this.settings.label(c),
      ar: c.nameAr ?? '',
      en: c.nameEn ?? '',
    }));
    if (!q) return items.slice(0, 5);
    const scored = items.map((item) => {
      const candidates = [item.label, item.ar, item.en, item.slug]
        .map((x) => this.normalizeCity(x))
        .filter(Boolean);
      let best = Number.MAX_SAFE_INTEGER;
      for (const cand of candidates) {
        if (cand.startsWith(q)) best = Math.min(best, 0);
        else if (cand.includes(q) || q.includes(cand)) best = Math.min(best, 1);
        else {
          const dist = this.editDistance(q, cand);
          const prefixDist = cand.length > q.length ? this.editDistance(q, cand.slice(0, q.length)) : dist;
          best = Math.min(best, 2 + Math.min(dist, prefixDist + 0.5));
        }
      }
      return { item, score: best };
    });
    scored.sort((a, b) => a.score - b.score);
    return scored.slice(0, 2).map((s) => s.item);
  });

  protected selectCitySuggestion(label: string): void {
    this.destination.set(label);
    this.cityDropdownOpen.set(false);
  }

  protected selectCategorySuggestion(slug: string): void {
    this.experienceCategory.set(slug);
    this.catDropdownOpen.set(false);
  }

  protected selectedCategoryLabel(): string {
    const slug = this.experienceCategory();
    if (!slug || slug === 'all') return this.i18n.text('experience.all');
    return this.settings.name('service', slug);
  }

  protected onDestinationInput(value: string): void {
    this.destination.set(value);
    if (this.view() === 'experiences') {
      this.cityDropdownOpen.set(true);
    }
  }

  private normalizeCity(value: string): string {
    return value
      .trim()
      .toLowerCase()
      .replace(/[\u064B-\u065F\u0670]/g, '')
      .replace(/[أإآ]/g, 'ا')
      .replace(/ة/g, 'ه')
      .replace(/ى/g, 'ي')
      .replace(/\s+/g, ' ');
  }

  private editDistance(a: string, b: string): number {
    const m = a.length;
    const n = b.length;
    if (!m) return n;
    if (!n) return m;
    const dp = Array.from({ length: n + 1 }, (_, j) => j);
    for (let i = 1; i <= m; i++) {
      let prev = dp[0];
      dp[0] = i;
      for (let j = 1; j <= n; j++) {
        const tmp = dp[j];
        dp[j] = a[i - 1] === b[j - 1] ? prev : 1 + Math.min(prev, dp[j], dp[j - 1]);
        prev = tmp;
      }
    }
    return dp[n];
  }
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
  protected get categories() {return this.settings.list('property').map(x=>x.slug);}
  protected readonly amenities = signal('');
  protected readonly filterCity = signal('');
  protected readonly browsingSection = computed(() => this.query().get('browse') === '1');
  private readonly groupedStays = computed(() => !this.browsingSection() && this.priceFilters().sort === 'newest');
  private readonly sectionCards = viewChildren<ElementRef<HTMLElement>>('sectionCard');
  protected readonly shelves = computed(() => {
    if (!this.groupedStays()) {
      const listings = this.listings();
      return listings.length ? [{ type: this.category() || 'all', listings }] : [];
    }
    const groups = new Map<string, Listing[]>();
    for (const listing of this.listings()) {
      const group = groups.get(listing.category);
      if (group) group.push(listing);
      else groups.set(listing.category, [listing]);
    }
    return Array.from(groups, ([type, listings]) => ({ type, listings }));
  });

  constructor() {
    afterNextRender(() => effect(onCleanup => {
      const cards = this.sectionCards();
      const observers = cards.map(({ nativeElement: card }) => {
        if (typeof IntersectionObserver === 'undefined') {
          card.classList.add('photos-visible');
          return null;
        }
        const rail = card.closest('.shelf-cards');
        const root = rail && getComputedStyle(rail).overflowX === 'auto' ? rail : null;
        const observer = new IntersectionObserver(entries => {
          if (!entries.some(entry => entry.isIntersecting && entry.intersectionRatio >= .65)) return;
          card.classList.add('photos-visible');
          observer.disconnect();
        }, { root, threshold: .65 });
        observer.observe(card);
        return observer;
      });
      onCleanup(() => observers.forEach(observer => observer?.disconnect()));
    }, { injector: this.injector }));
    effect(() => { this.category(); this.page.set(1); });
    afterNextRender(() => effect(onCleanup => {
      this.retryCount();
      this.page.set(1);
      this.loadingMore.set(false);
      const requestVersion = ++this.requestVersion;
      if (this.view() !== 'stays') return;
      this.status.set('loading');
      const filters = this.searchFilters(1);
      const results = this.groupedStays() && this.categories.length
        ? forkJoin((filters.category ? [filters.category] : this.categories).map(category =>
            this.catalog.list({ ...filters, category, pageSize: 5 })
          )).pipe(map(sections => ({ items: sections.flatMap(section => section.items), totalPages: 1 })))
        : this.catalog.list(filters);
      const request = results.subscribe({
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

  protected loadNextPage(): void {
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

  protected sectionPhotos(listings: Listing[]): string[] {
    return Array.from(new Set([
      ...listings.map(listing => listing.imageUrl),
      ...listings.flatMap(listing => listing.galleryUrls ?? []),
    ].filter(Boolean))).slice(0, 3);
  }

  protected scrollToSectionResults(): void {
    window.scrollTo({ top: 0, behavior: 'instant' });
  }

  private searchFilters(page: number): ListingSearch {
    return {
      ...this.submittedSearch(), destination: this.filterCity() || this.submittedSearch().destination, amenities: this.amenities(), ...this.priceFilters(), page,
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
    this.filterCity.set(String(data.get('city') ?? ''));
    this.amenities.set(data.getAll('amenity').join(','));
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

