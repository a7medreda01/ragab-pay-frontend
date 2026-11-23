import {
  afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, ElementRef, inject, input, signal, viewChild,
} from '@angular/core';
import { RouterLink } from '@angular/router';
import type { Map as LeafletMap } from 'leaflet';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Icon } from '../../core/icons/icon';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { MapTiles, RegionMapApi } from '../../core/maps/region-map-api';
import { loadLeaflet } from '../../core/maps/load-leaflet';
import { Listing } from '../listing';

@Component({
  selector: 'app-listing-location',
  imports: [Icon, RouterLink, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="location-card">
      <div class="location-heading">
        <div class="location-icon"><app-icon name="map" /></div>
        <div>
          <h3>{{ listing().location || ('map.locationUnavailable' | translate) }}</h3>
          @if (listing().mapPoint) { <p>{{ 'map.approximate' | translate }}</p> }
        </div>
      </div>
      @if (listing().mapPoint; as point) {
        <div #surface class="surface" dir="ltr" role="region" [attr.aria-label]="'map.title' | translate"></div>
        <div class="footer">
          <a [routerLink]="['/']" [queryParams]="{view:'map',region:point.regionSlug,listing:listing().id}">
            {{ 'map.openListing' | translate }}
          </a>
          @if (tiles(); as source) {
            <a class="attribution" [href]="source.attributionUrl" dir="ltr">{{ source.attribution }}</a>
          }
        </div>
      }
    </div>
  `,
  styles: [`
    .location-card { margin-block: 14px; overflow: hidden; border: 1px solid var(--line); border-radius: 16px; background: var(--surface); }
    .location-heading { display: flex; gap: 12px; align-items: center; padding: 14px; }
    .location-heading h3 { margin: 0; font-size: 1rem; }
    p { margin: 4px 0 0; color: var(--muted); font-size: .79rem; }
    .location-icon { display: grid; place-items: center; flex: none; width: 41px; height: 41px; border-radius: 11px; background: var(--surface-subtle); color: var(--blue); }
    .surface { block-size: clamp(210px, 30vw, 390px); background: #e8f0f6; isolation: isolate; }
    .footer { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 0 12px; padding-inline: 14px; }
    .footer a { display: inline-flex; min-height: 44px; align-items: center; font-weight: 700; font-size: .83rem; }
    .footer .attribution { color: var(--muted); font-size: .7rem; font-weight: 400; }
  `],
})
export class ListingLocation {
  readonly listing = input.required<Listing>();
  protected readonly tiles = signal<MapTiles | null>(null);
  private readonly surface = viewChild<ElementRef<HTMLElement>>('surface');
  private readonly api = inject(RegionMapApi);
  private readonly i18n = inject(I18nService);
  private readonly destroy = inject(DestroyRef);
  private map?: LeafletMap;
  private observer?: IntersectionObserver;

  constructor() {
    afterNextRender(() => {
      const surface = this.surface()?.nativeElement;
      if (!surface) return;
      this.observer = new IntersectionObserver(entries => {
        if (!entries.some(entry => entry.isIntersecting)) return;
        this.observer?.disconnect();
        void this.draw(surface);
      }, { rootMargin: '100px' });
      this.observer.observe(surface);
    });
    this.destroy.onDestroy(() => {
      this.observer?.disconnect();
      this.map?.remove();
    });
  }

  private async draw(surface: HTMLElement): Promise<void> {
    const item = this.listing();
    if (!item.mapPoint) return;
    try {
      const leaflet = await loadLeaflet();
      if (this.destroy.destroyed) return;
      const { latitude, longitude } = item.mapPoint;
      const map = leaflet.map(surface, { attributionControl: false, zoomControl: false, scrollWheelZoom: false })
        .setView([latitude, longitude], 14);
      this.map = map;
      const icon = leaflet.divIcon({ className: 'regional-pin regional-pin-focused', iconSize: [30, 30] });
      leaflet.marker([latitude, longitude], { icon, title: item.location, interactive: false }).addTo(map);
      leaflet.control.zoom({ zoomInTitle: this.i18n.text('map.zoomIn'), zoomOutTitle: this.i18n.text('map.zoomOut') }).addTo(map);
      this.api.tiles().pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: source => {
          if (!source.template?.startsWith('https://')) return;
          leaflet.tileLayer(source.template, { maxZoom: 19 }).addTo(map);
          this.tiles.set(source);
        },
        error: () => {},
      });
    } catch {
      // The location and link remain available if the interactive preview cannot load.
    }
  }
}
