import { Skeleton } from '../../shared/skeleton/skeleton';
import {
  afterNextRender,
  ChangeDetectionStrategy,
  Component,
  computed,
  DestroyRef,
  ElementRef,
  HostListener,
  inject,
  Injector,
  input,
  signal,
  viewChild,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import type { LayerGroup, Map as LeafletMap, Marker, Point } from 'leaflet';
import { catchError, distinctUntilChanged, EMPTY, forkJoin, map, of, Subject, switchMap } from 'rxjs';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { MapBounds, MapPin, MapRegion, MapTiles, RegionMapApi, RegionPins } from '../../core/maps/region-map-api';
import { loadLeaflet } from '../../core/maps/load-leaflet';
import { CatalogService } from '../catalog.service';
import { Listing } from '../listing';
import { ListingSheet } from '../listing-sheet/listing-sheet';

@Component({
  selector: 'app-region-map',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [RouterLink, TranslatePipe, Skeleton, ListingSheet],
  templateUrl: './region-map.html',
  styleUrl: './region-map.css',
})
export class RegionMap {
  readonly embedded = input(false);
  private readonly api = inject(RegionMapApi);
  private readonly catalog = inject(CatalogService);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);
  private readonly destroy = inject(DestroyRef);
  private readonly injector = inject(Injector);
  private readonly surface = viewChild.required<ElementRef<HTMLElement>>('surface');
  private readonly shell = viewChild<ElementRef<HTMLElement>>('mapShell');
  private readonly requests = new Subject<{ bounds?: MapBounds | null }>();
  private readonly listingRequests = new Subject<string | null>();

  private leaflet?: typeof import('leaflet');
  private map?: LeafletMap;
  private markers?: LayerGroup;
  private pinMarkers = new Map<string, Marker>();
  private tiles?: MapTiles;
  private moveTimer?: ReturnType<typeof setTimeout>;
  private programmaticMove = false;
  private touchStartY = 0;

  protected readonly i18n = inject(I18nService);
  protected readonly regions = signal<MapRegion[]>([]);
  protected readonly region = signal('');
  protected readonly category = signal('');
  protected readonly minPrice = signal<number | null>(null);
  protected readonly maxPrice = signal<number | null>(null);
  protected readonly guests = signal<number | null>(null);
  protected readonly categories = ['apartment', 'chalet', 'villa', 'corporate'];
  protected readonly result = signal<RegionPins | null>(null);
  protected readonly error = signal(false);
  protected readonly loading = signal(false);
  protected readonly listing = signal<Listing | null>(null);
  protected readonly listingError = signal(false);
  protected readonly attribution = signal<MapTiles | null>(null);

  protected readonly selectedPin = signal<MapPin | null>(null);
  protected readonly hoveredId = signal<string | null>(null);
  protected readonly visitedIds = signal<Set<string>>(new Set());
  protected readonly savedIds = signal<Set<string>>(new Set());
  protected readonly slideIndex = signal(0);
  protected readonly showSearchArea = signal(false);
  protected readonly mobileView = signal<'map' | 'list'>('map');
  protected readonly isFullscreen = signal(false);
  protected readonly filtersOpen = signal(false);
  protected readonly visiblePinIds = signal<Set<string> | null>(null);

  protected readonly activeFilterCount = computed(() => {
    let count = 0;
    if (this.category()) count++;
    if (this.minPrice()) count++;
    if (this.maxPrice()) count++;
    if (this.guests()) count++;
    return count;
  });

  protected readonly visiblePins = computed(() => {
    const pins = this.result()?.pins ?? [];
    if (this.mobileView() === 'list') return pins;
    const vis = this.visiblePinIds();
    if (!vis || (vis.size === 0 && !this.showSearchArea())) return pins;
    return pins.filter(p => vis.has(p.id));
  });

  protected readonly selectedImages = computed(() => {
    const pin = this.selectedPin();
    if (!pin) return [];
    const imgs = pin.thumbnails?.filter(Boolean) ?? [];
    return imgs.length ? imgs : ['/assets/placeholder-stay.jpg'];
  });

  private focusId: string | null = null;

  constructor() {
    this.listingRequests.pipe(switchMap(id => {
      this.listingError.set(false);
      return id ? this.catalog.getById(id, this.i18n.language()).pipe(catchError(() => {
        this.listingError.set(true);
        return EMPTY;
      })) : EMPTY;
    }), takeUntilDestroyed(this.destroy)).subscribe(listing => this.listing.set(listing));

    this.requests.pipe(switchMap(({ bounds }) => {
      this.error.set(false);
      if (!this.region()) { this.loading.set(false); return EMPTY; }
      this.loading.set(true);
      return this.api.map(this.region(), this.i18n.language(), {
        category: this.category(),
        minPrice: this.minPrice(),
        maxPrice: this.maxPrice(),
        guests: this.guests(),
        bounds: bounds ?? null,
      }).pipe(catchError(() => {
        this.loading.set(false);
        this.error.set(true);
        return EMPTY;
      }));
    }), takeUntilDestroyed(this.destroy)).subscribe(result => {
      const prevRegion = this.result()?.region.slug;
      this.result.set(result);
      this.loading.set(false);
      this.showSearchArea.set(false);
      afterNextRender(() => {
        if (this.result() !== result) return;
        if (!this.map || prevRegion !== result.region.slug) {
          this.draw(result);
        } else if (this.leaflet && this.map) {
          this.drawMarkers(this.leaflet, this.map, result.pins);
        }
      }, { injector: this.injector });
    });

    afterNextRender(() => void this.initialize());
    this.destroy.onDestroy(() => {
      if (this.moveTimer) clearTimeout(this.moveTimer);
      this.destroyMap();
    });
  }

  @HostListener('document:keydown.escape')
  protected onEscape(): void {
    if (this.selectedPin()) this.closePreview();
  }

  private reducedMotion(): boolean {
    return typeof window !== 'undefined' && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
  }

  protected formatPrice(amount: number): string {
    const ar = this.i18n.language() === 'ar';
    const num = new Intl.NumberFormat(ar ? 'ar-EG-u-nu-arab' : 'en-EG', { maximumFractionDigits: 0 }).format(amount);
    return ar ? `${num} ج.م` : `${num} EGP`;
  }

  protected formatPeriod(period?: string): string {
    const ar = this.i18n.language() === 'ar';
    if (period === 'Month') return ar ? 'شهر' : 'mo';
    if (period === 'Week') return ar ? 'أسبوع' : 'wk';
    if (period === 'Year') return ar ? 'سنة' : 'yr';
    return ar ? 'ليلة' : 'night';
  }

  protected categoryLabel(code?: string | null): string {
    if (!code) return '';
    return this.i18n.text('category.' + code);
  }

  protected formatNumber(n: number): string {
    const ar = this.i18n.language() === 'ar';
    return new Intl.NumberFormat(ar ? 'ar-EG-u-nu-arab' : 'en-EG', { maximumFractionDigits: 0 }).format(n);
  }

  private initialize(): void {
    this.error.set(false);
    this.loading.set(true);
    forkJoin({
      leaflet: loadLeaflet(),
      regions: this.api.regions(),
      tiles: this.api.tiles().pipe(catchError(() => of(null))),
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: ({ leaflet, regions, tiles }) => {
        this.leaflet = leaflet;
        this.regions.set(regions);
        this.tiles = tiles ?? undefined;
        if (tiles?.template?.startsWith('https://')) this.attribution.set(tiles);
        this.route.queryParamMap.pipe(
          map(params => ({ region: params.get('region'), listing: params.get('listing') })),
          distinctUntilChanged((a, b) => a.region === b.region && a.listing === b.listing),
          takeUntilDestroyed(this.destroy),
        ).subscribe(({ region, listing }) => {
          const matched = regions.find(item => item.slug === region);
          const slug = matched?.slug ?? regions[0]?.slug ?? '';
          this.region.set(slug);
          this.focusId = listing;
          this.selectedPin.set(null);
          this.requests.next({});
        });
      },
      error: () => { this.loading.set(false); this.error.set(true); },
    });
  }

  protected selectRegion(slug: string): void {
    this.selectedPin.set(null);
    void this.router.navigate([], {
      relativeTo: this.route,
      queryParams: { region: slug || null, listing: null },
      queryParamsHandling: 'merge',
      replaceUrl: true,
    });
  }

  protected selectCategory(category: string): void {
    this.category.set(category);
    this.requests.next({});
  }

  protected updateMinPrice(val: string): void {
    const n = val ? Number(val) : null;
    this.minPrice.set(n && n > 0 ? n : null);
    this.requests.next({});
  }

  protected updateMaxPrice(val: string): void {
    const n = val ? Number(val) : null;
    this.maxPrice.set(n && n > 0 ? n : null);
    this.requests.next({});
  }

  protected updateGuests(val: string): void {
    const n = val ? Number(val) : null;
    this.guests.set(n && n > 0 ? n : null);
    this.requests.next({});
  }

  protected searchThisArea(): void {
    if (!this.map) return;
    const b = this.map.getBounds();
    this.showSearchArea.set(false);
    this.requests.next({
      bounds: { south: b.getSouth(), west: b.getWest(), north: b.getNorth(), east: b.getEast() },
    });
  }

  protected locateMe(): void {
    if (!this.map || !navigator.geolocation) return;
    navigator.geolocation.getCurrentPosition(pos => {
      const { latitude, longitude } = pos.coords;
      this.programmaticMove = true;
      if (this.reducedMotion()) this.map?.setView([latitude, longitude], 14, { animate: false });
      else this.map?.flyTo([latitude, longitude], 14, { duration: 0.7 });
    });
  }

  protected toggleFullscreen(): void {
    const el = this.shell()?.nativeElement;
    if (!el) return;
    if (!document.fullscreenElement) {
      void el.requestFullscreen?.().then(() => {
        this.isFullscreen.set(true);
        setTimeout(() => this.map?.invalidateSize(), 120);
      });
    } else {
      void document.exitFullscreen?.().then(() => {
        this.isFullscreen.set(false);
        setTimeout(() => this.map?.invalidateSize(), 120);
      });
    }
  }

  protected setMobileView(view: 'map' | 'list'): void {
    this.mobileView.set(view);
    if (view === 'map') setTimeout(() => this.map?.invalidateSize(), 80);
  }

  protected retry(): void {
    if (this.regions().length) this.requests.next({});
    else void this.initialize();
  }

  protected hoverListing(id: string | null): void {
    this.hoveredId.set(id);
    this.syncPinClasses();
  }

  protected selectPin(pin: MapPin): void {
    const nextVisited = new Set(this.visitedIds());
    nextVisited.add(pin.id);
    this.visitedIds.set(nextVisited);
    this.syncPinClasses();
    this.listingRequests.next(pin.id);
  }

  protected closePreview(): void {
    this.selectedPin.set(null);
    this.syncPinClasses();
  }

  protected prevSlide(event: Event): void {
    event.stopPropagation();
    const len = this.selectedImages().length;
    if (len <= 1) return;
    this.slideIndex.set((this.slideIndex() - 1 + len) % len);
  }

  protected nextSlide(event: Event): void {
    event.stopPropagation();
    const len = this.selectedImages().length;
    if (len <= 1) return;
    this.slideIndex.set((this.slideIndex() + 1) % len);
  }

  protected toggleSaved(event: Event, id: string): void {
    event.stopPropagation();
    const next = new Set(this.savedIds());
    if (next.has(id)) next.delete(id);
    else next.add(id);
    this.savedIds.set(next);
  }

  protected openDetails(event: MouseEvent, id: string): void {
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    this.listingRequests.next(id);
  }

  protected onSheetTouchStart(e: TouchEvent): void {
    this.touchStartY = e.touches[0]?.clientY ?? 0;
  }

  protected onSheetTouchEnd(e: TouchEvent): void {
    const endY = e.changedTouches[0]?.clientY ?? 0;
    if (endY - this.touchStartY > 65) this.closePreview();
  }

  private draw({ region, pins }: RegionPins): void {
    const L = this.leaflet;
    if (!L) return;
    this.destroyMap();
    const bounds = L.latLngBounds([region.south, region.west], [region.north, region.east]);
    const map = L.map(this.surface().nativeElement, {
      maxBounds: bounds.pad(0.25),
      maxBoundsViscosity: 0.85,
      maxZoom: 19,
      scrollWheelZoom: true,
      attributionControl: false,
      zoomControl: false,
    });
    this.map = map;
    this.programmaticMove = true;
    map.fitBounds(bounds, { maxZoom: region.zoom, animate: !this.reducedMotion() });
    map.setMinZoom(Math.max(4, map.getZoom() - 2));

    const focus = pins.find(pin => pin.id === this.focusId);
    if (focus) {
      map.setView([focus.latitude, focus.longitude], Math.max(15, map.getZoom()), { animate: false });
      this.selectPin(focus);
    }

    L.control.zoom({
      position: 'topleft',
      zoomInTitle: this.i18n.text('map.zoomIn'),
      zoomOutTitle: this.i18n.text('map.zoomOut'),
    }).addTo(map);

    // Use free OSM tiles with a calm Positron-like CSS filter on .leaflet-tile-pane (no API key needed)
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      noWrap: true,
      maxZoom: 19,
    }).addTo(map);

    this.markers = L.layerGroup().addTo(map);

    const redraw = () => {
      const currentPins = this.result()?.pins ?? [];
      this.drawMarkers(L, map, currentPins);
    };

    map.on('dragend', () => {
      this.programmaticMove = false;
      this.showSearchArea.set(true);
    });

    map.on('moveend zoomend', () => {
      if (this.moveTimer) clearTimeout(this.moveTimer);
      this.moveTimer = setTimeout(() => {
        redraw();
        if (this.programmaticMove) {
          this.programmaticMove = false;
        }
      }, 260);
    });

    map.on('click', () => {
      if (this.selectedPin()) this.closePreview();
    });

    redraw();
  }

  private drawMarkers(L: typeof import('leaflet'), map: LeafletMap, pins: MapPin[]): void {
    const layer = this.markers;
    if (!layer) return;
    const size = map.getSize();
    if (size.x <= 0 || size.y <= 0) return;
    layer.clearLayers();
    this.pinMarkers.clear();

    const viewBounds = map.getBounds().pad(0.12);
    const inView: MapPin[] = [];
    const visIds = new Set<string>();
    for (const pin of pins) {
      if (viewBounds.contains([pin.latitude, pin.longitude])) {
        inView.push(pin);
        visIds.add(pin.id);
      }
    }
    this.visiblePinIds.set(visIds);

    const groups: { anchor: Point; pins: MapPin[] }[] = [];
    for (const pin of inView) {
      const pixel = map.project([pin.latitude, pin.longitude]);
      const isSelected = pin.id === this.selectedPin()?.id;
      const group = isSelected
        ? undefined
        : groups.find(item =>
            item.pins[0].id !== this.selectedPin()?.id &&
            Math.abs(item.anchor.x - pixel.x) < 76 &&
            Math.abs(item.anchor.y - pixel.y) < 34);
      if (group) group.pins.push(pin);
      else groups.push({ anchor: pixel, pins: [pin] });
    }

    for (const { anchor, pins: group } of groups) {
      if (group.length === 1) {
        const pin = group[0];
        this.addPin(L, layer, pin, L.latLng(pin.latitude, pin.longitude));
        continue;
      }

      // Only cluster when 4+ units overlap; for 2-3 units spread them slightly so prices stay visible
      if (group.length < 4) {
        const center = map.unproject(anchor);
        const origin = map.latLngToContainerPoint(center);
        const stepX = 56;
        const stepY = 44;
        group.forEach((pin, idx) => {
          const offsetX = group.length === 2 ? (idx === 0 ? -stepX * 0.65 : stepX * 0.65) : (idx - 1) * stepX * 0.75;
          const offsetY = group.length === 3 && idx === 1 ? -stepY * 0.55 : idx % 2 === 0 ? -10 : 12;
          const pos = map.containerPointToLatLng(L.point(origin.x + offsetX, origin.y + offsetY));
          this.addPin(L, layer, pin, pos);
        });
        continue;
      }

      const sizeClass = group.length >= 30 ? 'size-lg' : group.length >= 10 ? 'size-md' : 'size-sm';
      const dim = group.length >= 30 ? 54 : group.length >= 10 ? 46 : 38;
      const minRate = Math.min(...group.map(p => p.nightlyRate));
      const ar = this.i18n.language() === 'ar';
      const tooltipText = ar
        ? `${this.formatNumber(group.length)} وحدة • من ${this.formatPrice(minRate)}`
        : `${group.length} stays • from ${this.formatPrice(minRate)}`;

      const clusterLabel = ar ? `${this.formatNumber(group.length)} وحدة` : `${group.length} stays`;
      const html = `<button type="button" class="rb-cluster-pin ${sizeClass}" aria-label="${tooltipText}">${clusterLabel}</button>`;
      const icon = L.divIcon({ className: 'rb-cluster-wrap', html, iconSize: undefined, iconAnchor: [38, 18] });
      const center = map.unproject(anchor);
      const marker = L.marker(center, { icon, title: tooltipText }).addTo(layer);
      marker.bindTooltip(tooltipText, { direction: 'top', offset: [0, -dim / 2], className: 'rb-cluster-tooltip' });

      marker.on('click', e => {
        L.DomEvent.stopPropagation(e);
        if (group.length <= 5) {
          // Spiderfy radially for small tight clusters
          layer.removeLayer(marker);
          const origin = map.latLngToContainerPoint(center);
          const radius = 58;
          group.forEach((pin, idx) => {
            const angle = (2 * Math.PI * idx) / group.length - Math.PI / 2;
            const pt = L.point(origin.x + radius * Math.cos(angle), origin.y + radius * Math.sin(angle));
            const pos = map.containerPointToLatLng(pt);
            L.polyline([center, pos], { color: '#134b7f', weight: 1.5, opacity: 0.55, interactive: false }).addTo(layer);
            this.addPin(L, layer, pin, pos, true);
          });
        } else {
          const groupBounds = L.latLngBounds(group.map(p => [p.latitude, p.longitude] as [number, number]));
          this.programmaticMove = true;
          if (this.reducedMotion()) map.fitBounds(groupBounds.pad(0.2), { animate: false });
          else map.flyToBounds(groupBounds.pad(0.2), { duration: 0.65 });
        }
      });
    }
  }

  private addPin(
    L: typeof import('leaflet'),
    layer: LayerGroup,
    pin: MapPin,
    position: ReturnType<typeof L.latLng>,
    spiderfied = false,
  ): Marker {
    const priceText = this.formatPrice(pin.nightlyRate);
    const periodText = this.formatPeriod(pin.pricePeriod);
    const typeText = this.categoryLabel(pin.categoryCode);
    const isSelected = this.selectedPin()?.id === pin.id;
    const isHovered = this.hoveredId() === pin.id;
    const isVisited = this.visitedIds().has(pin.id);
    const classes = [
      'rb-price-pin',
      isSelected ? 'is-selected' : '',
      isHovered ? 'is-hovered' : '',
      isVisited && !isSelected ? 'is-visited' : '',
    ].filter(Boolean).join(' ');

    const ariaLabel = `${pin.name} - ${priceText} / ${periodText}`;
    const btn = L.DomUtil.create('button', classes);
    btn.type = 'button';
    btn.setAttribute('aria-label', ariaLabel);
    const topLine = L.DomUtil.create('span', 'rb-pin-price', btn);
    topLine.textContent = `${priceText} / ${periodText}`;
    if (typeText) {
      const subLine = L.DomUtil.create('span', 'rb-pin-type', btn);
      subLine.textContent = typeText;
    }

    const icon = L.divIcon({
      className: 'rb-price-pin-wrap',
      html: btn,
      iconSize: undefined,
      iconAnchor: [52, 22],
    });

    const zIndexOffset = isSelected ? 1200 : isHovered ? 1100 : spiderfied ? 900 : 0;
    const marker = L.marker(position, { icon, zIndexOffset, keyboard: false }).addTo(layer);
    this.pinMarkers.set(pin.id, marker);

    marker.on('click', e => {
      L.DomEvent.stopPropagation(e);
      this.selectPin(pin);
    });
    marker.on('mouseover', () => this.hoverListing(pin.id));
    marker.on('mouseout', () => {
      if (this.hoveredId() === pin.id) this.hoverListing(null);
    });
    return marker;
  }

  private syncPinClasses(): void {
    const sel = this.selectedPin()?.id;
    const hov = this.hoveredId();
    const vis = this.visitedIds();
    this.pinMarkers.forEach((marker, id) => {
      const btn = marker.getElement()?.querySelector('.rb-price-pin');
      if (!btn) return;
      btn.classList.toggle('is-selected', id === sel);
      btn.classList.toggle('is-hovered', id === hov);
      btn.classList.toggle('is-visited', vis.has(id) && id !== sel);
      marker.setZIndexOffset(id === sel ? 1200 : id === hov ? 1100 : 0);
    });
  }

  private destroyMap(): void {
    this.map?.remove();
    this.map = undefined;
    this.markers = undefined;
    this.pinMarkers.clear();
  }
}
