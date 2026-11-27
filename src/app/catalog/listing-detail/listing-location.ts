import {
  afterNextRender, ChangeDetectionStrategy, Component, ElementRef, effect, inject, Injector, input, signal, viewChild,
} from '@angular/core';
import { RouterLink } from '@angular/router';
import { firstValueFrom } from 'rxjs';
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
          <h3>{{ listing().location || ('map.locationUnavailable' | translate) }} @if (listing().address) { <small style="font-weight:400;color:var(--muted);font-size:.82em">· {{ listing().address }}</small> }</h3>
          @if (listing().mapPoint) { <p>{{ 'map.approximate' | translate }}</p> }
        </div>
      </div>
      @if (listing().mapPoint; as point) {
        <div #surface class="surface" dir="ltr" role="region" [attr.aria-label]="'map.title' | translate"></div>
        @if (failed()) { <p class="map-message" role="status">{{ 'map.previewError' | translate }}</p> }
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
    .map-message { padding-inline: 14px; }
    .footer { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 0 12px; padding-inline: 14px; }
    .footer a { display: inline-flex; min-height: 44px; align-items: center; font-weight: 700; font-size: .83rem; }
    .footer .attribution { color: var(--muted); font-size: .7rem; font-weight: 400; }
  `],
})
export class ListingLocation {
  readonly listing = input.required<Listing>();
  protected readonly tiles = signal<MapTiles | null>(null);
  protected readonly failed = signal(false);
  private readonly surface = viewChild<ElementRef<HTMLElement>>('surface');
  private readonly api = inject(RegionMapApi);
  private readonly i18n = inject(I18nService);
  private readonly injector = inject(Injector);

  constructor() {
    afterNextRender(() => effect(onCleanup => {
      const surface = this.surface()?.nativeElement;
      const item = this.listing();
      const point = item.mapPoint;
      if (!surface || !point) return;
      this.failed.set(false);
      this.tiles.set(null);
      let disposed = false;
      let cleanMap: (() => void) | undefined;
      const draw = async () => {
        try {
          const [leaflet, source] = await Promise.all([loadLeaflet(), firstValueFrom(this.api.tiles())]);
          if (disposed) return;
          const { latitude, longitude } = point;
          const map = leaflet.map(surface, { attributionControl: false, zoomControl: false, scrollWheelZoom: false })
            .setView([latitude, longitude], 14);
          const resize = new ResizeObserver(() => map.invalidateSize({ pan: false, debounceMoveend: true }));
          cleanMap = () => { resize.disconnect(); map.remove(); };
          resize.observe(surface);
          const icon = leaflet.divIcon({ className: 'regional-pin regional-pin-focused', iconSize: [30, 30] });
          leaflet.marker([latitude, longitude], { icon, title: item.location, interactive: false }).addTo(map);
          leaflet.control.zoom({ zoomInTitle: this.i18n.text('map.zoomIn'), zoomOutTitle: this.i18n.text('map.zoomOut') }).addTo(map);
          if (!source.template) { this.failed.set(true); return; }
          const fallbackTemplate = 'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';
          let loadedTile = false;
          let usedFallback = false;
          const layer = leaflet.tileLayer(source.template || fallbackTemplate, { maxZoom: 19, referrerPolicy: 'strict-origin-when-cross-origin' })
            .on('tileload', () => { loadedTile = true; this.failed.set(false); })
            .on('tileerror', () => {
              if (!loadedTile && !usedFallback && source.template !== fallbackTemplate) {
                usedFallback = true;
                layer.setUrl(fallbackTemplate);
              }
            })
            .on('load', () => this.failed.set(!loadedTile))
            .addTo(map);
          this.tiles.set(source);
        } catch {
          if (!disposed) this.failed.set(true);
        }
      };
      const observer = new IntersectionObserver(entries => {
        if (!entries.some(entry => entry.isIntersecting)) return;
        observer.disconnect();
        void draw();
      });
      observer.observe(surface);
      onCleanup(() => { disposed = true; observer.disconnect(); cleanMap?.(); });
    }, { injector: this.injector }));
  }
}
