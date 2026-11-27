import { HttpClient } from '@angular/common/http';
import { loadLeaflet } from '../../core/maps/load-leaflet';
import type { Map as LeafletMap } from 'leaflet';
import { ChangeDetectionStrategy, afterNextRender, Component, DestroyRef, ElementRef, Injector, inject, input, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { firstValueFrom, forkJoin } from 'rxjs';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { MapRegion, PublicMapPoint, RegionMapApi } from '../../core/maps/region-map-api';

@Component({
  selector: 'app-map-point',
  imports: [TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './map-point.html',
  styleUrl: './map-point.css',
})
export class MapPoint {
  readonly admin = input(false);
  private readonly http = inject(HttpClient);
  private adminUrl() { return "/api/v1/admin/catalog/listings/" + encodeURIComponent(this.listingId()) + "/map-point"; }
  readonly listingId = input.required<string>();
  private readonly api = inject(RegionMapApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly regions = signal<MapRegion[] | null>(null);
  protected readonly point = signal<PublicMapPoint | null>(null);
  protected readonly busy = signal(false);
  protected readonly status = signal('');

  readonly preferredRegion = input('');
  readonly expanded = input(false);
  private readonly injector = inject(Injector);
  private readonly select = viewChild<ElementRef<HTMLSelectElement>>('regionSelect');
  private readonly canvas = viewChild<ElementRef<HTMLElement>>('canvas');
  private readonly latitude = viewChild<ElementRef<HTMLInputElement>>('lat');
  private readonly longitude = viewChild<ElementRef<HTMLInputElement>>('lng');

  private map?: LeafletMap;
  private mapVersion = 0;

  constructor() {
    afterNextRender(() => { if (this.expanded()) this.load(); });
    this.destroy.onDestroy(() => { this.mapVersion++; this.map?.remove(); });
  }

  protected async chooseRegion(slug: string, canvas: HTMLElement, latitude: HTMLInputElement, longitude: HTMLInputElement) {
    const version = ++this.mapVersion;
    this.map?.remove();
    this.map = undefined;
    const region = this.regions()?.find(row => row.slug === slug);
    if (!region) return;
    try {
      const [L, tiles] = await Promise.all([loadLeaflet(), firstValueFrom(this.api.tiles())]);
      if (version !== this.mapVersion) return;
      const bounds = L.latLngBounds([region.south, region.west], [region.north, region.east]);
      const map = this.map = L.map(canvas).fitBounds(bounds);
      const fallbackTile = 'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';
      const tileUrl = tiles.template || fallbackTile;
      let loadedTile = false;
      let usedFallback = false;
      const layer = L.tileLayer(tileUrl, { attribution: tiles.attribution ?? '© OpenStreetMap contributors' })
        .on('tileload', () => { loadedTile = true; })
        .on('tileerror', () => {
          if (!loadedTile && !usedFallback && tileUrl !== fallbackTile) {
            usedFallback = true;
            layer.setUrl(fallbackTile);
          }
        })
        .addTo(map);
      const old = this.point();
      const start = old?.regionSlug === slug ? L.latLng(old.latitude,old.longitude) : bounds.getCenter();
      const pinIcon = L.divIcon({
        className: 'map-pin-marker',
        html: '<svg width="32" height="42" viewBox="0 0 32 42" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M16 0C7.163 0 0 7.163 0 16c0 11.2 14.2 24.4 14.8 25a1.75 1.75 0 0 0 2.4 0C17.8 40.4 32 27.2 32 16 32 7.163 24.837 0 16 0z" fill="#0d5c8f"/><circle cx="16" cy="15" r="6" fill="#ffffff"/></svg>',
        iconSize: [32, 42],
        iconAnchor: [16, 42],
      });
      const marker = L.marker(start, { draggable: true, icon: pinIcon }).addTo(map);
      const update = () => {
        const value=marker.getLatLng();
        latitude.value=value.lat.toFixed(3);
        longitude.value=value.lng.toFixed(3);
      };
      marker.on('dragend',update);
      map.on('click',e=>{marker.setLatLng(e.latlng);update();});
      update();
      setTimeout(() => map.invalidateSize(), 120);
    } catch { if (version === this.mapVersion) this.status.set('map.error'); }
  }

  protected open(event: Event): void {
    if ((event.currentTarget as HTMLDetailsElement).open) this.load();
  }

  private load() {
    if (this.regions() || this.busy()) return;
    this.busy.set(true);
    this.status.set('');
    forkJoin({ regions: this.api.regions(), point: this.admin() ? this.http.get<PublicMapPoint | null>(this.adminUrl()) : this.api.point(this.listingId()) })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: ({ regions, point }) => { this.regions.set(regions); this.point.set(point); this.busy.set(false);
          if (this.expanded()) afterNextRender(() => {
            const select = this.select()?.nativeElement;
            const canvas = this.canvas()?.nativeElement;
            const lat = this.latitude()?.nativeElement;
            const lng = this.longitude()?.nativeElement;
            if (select && canvas && lat && lng) {
              if (!select.value && regions.length) select.value = this.preferredRegion() || point?.regionSlug || regions[0].slug;
              if (select.value) void this.chooseRegion(select.value, canvas, lat, lng);
            }
          }, { injector: this.injector }); },
        error: () => this.finish('map.error'),
      });
  }

  protected save(event: SubmitEvent): void {
    event.preventDefault();
    if (this.busy()) return;
    const fields = new FormData(event.currentTarget as HTMLFormElement);
    const point = {
      regionSlug: String(fields.get('region')), latitude: Number(fields.get('latitude')),
      longitude: Number(fields.get('longitude')),
    };
    this.busy.set(true);
    (this.admin() ? this.http.put<void>(this.adminUrl(), point) : this.api.savePoint(this.listingId(), point)).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.point.set(point); this.finish('map.saved'); },
      error: () => this.finish('map.error'),
    });
  }

  protected remove(): void {
    if (this.busy()) return;
    this.busy.set(true);
    (this.admin() ? this.http.delete<void>(this.adminUrl()) : this.api.removePoint(this.listingId())).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.point.set(null); this.finish('map.removed'); },
      error: () => this.finish('map.error'),
    });
  }

  private finish(status: string): void {
    this.busy.set(false);
    this.status.set(status);
    if (status === 'map.saved') setTimeout(() => { if (this.status() === 'map.saved') this.status.set(''); }, 2500);
  }
}

