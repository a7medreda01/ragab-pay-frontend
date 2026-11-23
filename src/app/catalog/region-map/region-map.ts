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

@Component({
  selector: 'app-region-map',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [CurrencyPipe, RouterLink, TranslatePipe, Skeleton],
  templateUrl: './region-map.html',
  styleUrl: './region-map.css',
})
export class RegionMap {
  readonly embedded = input(false);
  private readonly api = inject(RegionMapApi);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);
  private readonly destroy = inject(DestroyRef);
  private readonly injector = inject(Injector);
  private readonly surface = viewChild.required<ElementRef<HTMLElement>>('surface');
  private readonly requests = new Subject<void>();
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
  protected readonly selected = signal<MapPin[]>([]);
  protected readonly attribution = signal<MapTiles | null>(null);

  constructor() {
    this.requests.pipe(switchMap(() => {
      this.error.set(false);
      this.selected.set([]);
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

  private async initialize(): Promise<void> {
    try { this.leaflet = await loadLeaflet(); }
    catch { this.error.set(true); return; }
    if (this.destroy.destroyed) return;
    forkJoin({ regions: this.api.regions(), tiles: this.api.tiles().pipe(catchError(() => of(null))) })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: ({ regions, tiles }) => {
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
        error: () => this.error.set(true),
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
      this.selected.set([focus]);
    }
    L.control.zoom({ zoomInTitle: this.i18n.text('map.zoomIn'), zoomOutTitle: this.i18n.text('map.zoomOut') }).addTo(map);
    if (this.tiles?.template?.startsWith('https://')) L.tileLayer(this.tiles.template, { bounds, noWrap: true }).addTo(map);
    this.markers = L.layerGroup().addTo(map);
    const update = () => this.drawMarkers(L, map, pins);
    map.on('zoomend', update);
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
        groups.find(item => item.pins[0].id !== this.focusId && item.anchor.distanceTo(pixel) < 52);
      if (group) group.pins.push(pin);
      else groups.push({ anchor: pixel, pins: [pin] });
    }
    for (const { anchor, pins: group } of groups) {
      if (group.length === 1) {
        const pin = group[0];
        const icon = L.divIcon({ className: pin.id === this.focusId ? 'regional-pin regional-pin-focused' : 'regional-pin',
          iconSize: [30, 30] });
        const marker = L.marker([pin.latitude, pin.longitude], { icon, title: pin.name })
          .on('click', () => this.selected.set([pin])).addTo(layer);
        marker.getElement()?.setAttribute('aria-label', pin.name);
        continue;
      }
      const bounds = L.latLngBounds(group.map(pin => L.latLng(pin.latitude, pin.longitude)));
      const title = this.i18n.text('map.cluster').replace('{count}', String(group.length));
      const icon = L.divIcon({ className: 'regional-cluster', html: String(group.length), iconSize: [44, 44] });
      const marker = L.marker(map.unproject(anchor), { icon, title }).on('click', () => {
        if (map.getZoom() >= 19) this.selected.set(group);
        else map.setView(bounds.getCenter(), Math.min(map.getZoom() + 2, 19), { animate: false });
      }).addTo(layer);
      marker.getElement()?.setAttribute('aria-label', title);
    }
  }

  private destroyMap(): void {
    this.map?.remove();
    this.map = undefined;
    this.markers = undefined;
  }
}
