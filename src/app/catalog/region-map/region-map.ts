import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, ElementRef, inject, Injector, input, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import type { LayerGroup, Map as LeafletMap, Point } from 'leaflet';
import { catchError, distinctUntilChanged, EMPTY, forkJoin, map, of, Subject, switchMap } from 'rxjs';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { MapPin, MapRegion, MapTiles, RegionMapApi, RegionPins } from '../../core/maps/region-map-api';
import { loadLeaflet } from '../../core/maps/load-leaflet';
import { CatalogService } from '../catalog.service';
import { Listing } from '../listing';
import { ListingSheet } from '../listing-sheet/listing-sheet';

@Component({
  selector: 'app-region-map',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton, ListingSheet],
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
  private readonly requests = new Subject<void>();
  private readonly listingRequests = new Subject<string | null>();
  private leaflet?: typeof import('leaflet');
  private map?: LeafletMap;
  private markers?: LayerGroup;
  private tiles?: MapTiles;
  protected readonly i18n = inject(I18nService);
  protected readonly regions = signal<MapRegion[]>([]);
  protected readonly region = signal('');
  protected readonly category = signal('');
  protected readonly categories = ['apartment', 'chalet', 'villa', 'corporate'];
  protected readonly result = signal<RegionPins | null>(null);
  protected readonly error = signal(false);
  protected readonly loading = signal(false);
  protected readonly listing = signal<Listing | null>(null);
  protected readonly listingError = signal(false);
  protected readonly attribution = signal<MapTiles | null>(null);

  constructor() {
    this.listingRequests.pipe(switchMap(id => {
      this.listingError.set(false);
      return id ? this.catalog.getById(id, this.i18n.language()).pipe(catchError(() => {
        this.listingError.set(true);
        return EMPTY;
      })) : EMPTY;
    }), takeUntilDestroyed(this.destroy)).subscribe(listing => this.listing.set(listing));
    this.requests.pipe(switchMap(() => {
      this.error.set(false);
      this.listingRequests.next(null);
      this.listing.set(null);
      this.result.set(null);
      this.destroyMap();
      if (!this.region()) { this.loading.set(false); return EMPTY; }
      this.loading.set(true);
      return this.api.map(this.region(), this.i18n.language(), this.category()).pipe(catchError(() => {
        this.loading.set(false); this.error.set(true); return EMPTY;
      }));
    }), takeUntilDestroyed(this.destroy)).subscribe(result => {
      this.result.set(result);
      this.loading.set(false);
      afterNextRender(() => {
        if (this.result() === result) this.draw(result);
      }, { injector: this.injector });
    });
    afterNextRender(() => void this.initialize());
    this.destroy.onDestroy(() => this.destroyMap());
  }

  private initialize(): void {
    this.error.set(false);
    this.loading.set(true);
    forkJoin({ leaflet: loadLeaflet(), regions: this.api.regions(), tiles: this.api.tiles().pipe(catchError(() => of(null))) })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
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
            const slug = matched?.slug ?? (this.embedded() ? regions[0]?.slug : undefined) ?? '';
            this.region.set(slug);
            this.focusId = listing;
            this.requests.next();
          });
        },
        error: () => { this.loading.set(false); this.error.set(true); },
      });
  }

  protected selectRegion(slug: string): void {
    void this.router.navigate([], { relativeTo: this.route, queryParams: { region: slug || null, listing: null },
      queryParamsHandling: 'merge', replaceUrl: true });
  }

  protected selectCategory(category: string): void {
    this.category.set(category);
    this.requests.next();
  }

  protected retry(): void {
    if (this.regions().length) this.requests.next();
    else void this.initialize();
  }

  protected openResult(event: MouseEvent, id: string): void {
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    this.listingRequests.next(id);
  }

  private focusId: string | null = null;

  private draw({ region, pins }: RegionPins): void {
    const L = this.leaflet;
    if (!L) return;
    const bounds = L.latLngBounds([region.south, region.west], [region.north, region.east]);
    const map = L.map(this.surface().nativeElement, {
      maxBounds: bounds, maxBoundsViscosity: 1, maxZoom: 19, scrollWheelZoom: false,
      attributionControl: false, zoomControl: false,
    });
    this.map = map;
    map.fitBounds(bounds, { maxZoom: region.zoom, animate: false });
    map.setMinZoom(map.getZoom());
    const focus = pins.find(pin => pin.id === this.focusId);
    if (focus) {
      map.setView([focus.latitude, focus.longitude], Math.max(15, map.getZoom()), { animate: false });
    }
    L.control.zoom({ zoomInTitle: this.i18n.text('map.zoomIn'), zoomOutTitle: this.i18n.text('map.zoomOut') }).addTo(map);
    if (this.tiles?.template?.startsWith('https://')) L.tileLayer(this.tiles.template, { noWrap: true }).addTo(map);
    this.markers = L.layerGroup().addTo(map);
    const update = () => this.drawMarkers(L, map, pins);
    map.on('zoomend click', update);
    update();
  }

  private drawMarkers(L: typeof import('leaflet'), map: LeafletMap, pins: MapPin[]): void {
    const layer = this.markers;
    if (!layer) return;
    layer.clearLayers();
    const groups: { anchor: Point; pins: MapPin[] }[] = [];
    for (const pin of pins) {
      const pixel = map.project([pin.latitude, pin.longitude]);
      const group = pin.id === this.focusId ? undefined :
        groups.find(item => item.pins[0].id !== this.focusId &&
          Math.abs(item.anchor.x - pixel.x) < 116 && Math.abs(item.anchor.y - pixel.y) < 34);
      if (group) group.pins.push(pin);
      else groups.push({ anchor: pixel, pins: [pin] });
    }
    for (const { anchor, pins: group } of groups) {
      if (group.length === 1) {
        const pin = group[0];
        this.addPin(L, layer, pin, L.latLng(pin.latitude, pin.longitude));
        continue;
      }
      const title = this.i18n.text('map.cluster').replace('{count}', String(group.length));
      const icon = L.divIcon({ className: 'regional-cluster', html: String(group.length), iconSize: [44, 44] });
      const center = map.unproject(anchor);
      const marker = L.marker(center, { icon, title }).addTo(layer);
      marker.on('click', () => {
        this.drawMarkers(L, map, pins);
        // Remove the rebuilt cluster, leaving the other groups on the map.
        layer.eachLayer(item => {
          if (item instanceof L.Marker && item.getLatLng().equals(center) &&
              item.getElement()?.classList.contains('regional-cluster')) layer.removeLayer(item);
        });
        const origin = map.latLngToContainerPoint(center);
        const size = map.getSize();
        const columns = Math.min(group.length, Math.max(1, Math.floor((size.x - 16) / 124)));
        const rows = Math.ceil(group.length / columns);
        const width = (columns - 1) * 124;
        const height = (rows - 1) * 42;
        const left = Math.max(62, Math.min(origin.x - width / 2, size.x - 62 - width));
        const top = Math.max(23, Math.min(origin.y - height / 2, size.y - 23 - height));
        group.forEach((pin, index) => {
          const point = L.point(left + index % columns * 124, top + Math.floor(index / columns) * 42);
          const position = map.containerPointToLatLng(point);
          L.polyline([center, position], { color: '#34618b', weight: 1.5, interactive: false }).addTo(layer);
          const expanded = this.addPin(L, layer, pin, position, true);
          if (index === 0) expanded.getElement()?.focus({ preventScroll: true });
        });
      });
      marker.getElement()?.setAttribute('aria-label', title);
    }
  }

  private addPin(L: typeof import('leaflet'), layer: LayerGroup, pin: MapPin,
    position: ReturnType<typeof L.latLng>, expanded = false) {
    const name = L.DomUtil.create('bdi', 'region-pin-text');
    name.textContent = pin.name;
    const focused = pin.id === this.focusId ? ' regional-pin-focused' : '';
    const icon = L.divIcon({
      className: 'regional-pin region-pin-name' + focused + (expanded ? ' region-pin-expanded' : ''),
      html: name, iconSize: [112, 32],
    });
    const marker = L.marker(position, { icon, title: pin.name, zIndexOffset: expanded ? 1000 : 0,
      autoPanOnFocus: !expanded }).addTo(layer);
    marker.on('click', () => {
      marker.getElement()?.focus({ preventScroll: true });
      this.listingRequests.next(pin.id);
    });
    marker.getElement()?.setAttribute('aria-label', pin.name);
    return marker;
  }

  private destroyMap(): void {
    this.map?.remove();
    this.map = undefined;
    this.markers = undefined;
  }
}
