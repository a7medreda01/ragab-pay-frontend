import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import { catchError, map, of } from 'rxjs';

export interface MapRegion {
  slug: string; nameAr: string; nameEn: string;
  south: number; west: number; north: number; east: number; zoom: number;
}
export interface MapPin { id: string; name: string; nightlyRate: number; latitude: number; longitude: number; }
export interface RegionPins { region: MapRegion; pins: MapPin[]; truncated: boolean; }
export interface PublicMapPoint { regionSlug: string; latitude: number; longitude: number; }
export interface MapTiles { template: string | null; attribution: string | null; attributionUrl: string | null; }
const defaultTiles: MapTiles = {
  template: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  attribution: '© OpenStreetMap contributors',
  attributionUrl: 'https://www.openstreetmap.org/copyright',
};

@Injectable({ providedIn: 'root' })
export class RegionMapApi {
  private readonly http = inject(HttpClient);
  private readonly regionsUrl = '/api/v1/regions';
  regions() { return this.http.get<MapRegion[]>(this.regionsUrl); }
  tiles() {
    return this.http.get<MapTiles>(this.regionsUrl + '/tiles').pipe(
      map(source => source?.template?.startsWith('https://') ? source : defaultTiles),
      catchError(() => of(defaultTiles)),
    );
  }
  map(slug: string, language: string, category: string) {
    return this.http.get<RegionPins>(this.regionsUrl + '/' + encodeURIComponent(slug) + '/map', {
      params: category ? { language, category } : { language },
    });
  }
  point(id: string) { return this.http.get<PublicMapPoint | null>(this.pointUrl(id)); }
  savePoint(id: string, data: PublicMapPoint) { return this.http.put<void>(this.pointUrl(id), data); }
  removePoint(id: string) { return this.http.delete<void>(this.pointUrl(id)); }
  private pointUrl(id: string) { return '/api/v1/host/listings/' + encodeURIComponent(id) + '/map-point'; }
}
