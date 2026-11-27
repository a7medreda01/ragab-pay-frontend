import { HttpClient, HttpParams } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import { catchError, map, Observable, of, tap } from 'rxjs';

export interface MapRegion {
  slug: string; nameAr: string; nameEn: string;
  south: number; west: number; north: number; east: number; zoom: number;
}
export interface MapPin {
  id: string;
  name: string;
  nightlyRate: number;
  pricePeriod?: string;
  categoryCode?: string | null;
  latitude: number;
  longitude: number;
  location?: string;
  guests?: number;
  bedrooms?: number | null;
  thumbnails?: string[];
  rating?: number | null;
}
export interface RegionPins { region: MapRegion; pins: MapPin[]; truncated: boolean; }
export interface PublicMapPoint { regionSlug: string; latitude: number; longitude: number; }
export interface MapTiles { template: string | null; attribution: string | null; attributionUrl: string | null; }
export interface MapBounds { south: number; west: number; north: number; east: number; }
export interface MapQueryFilters {
  category?: string;
  minPrice?: number | null;
  maxPrice?: number | null;
  guests?: number | null;
  bounds?: MapBounds | null;
}

const defaultTiles: MapTiles = {
  template: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  attribution: '© OpenStreetMap',
  attributionUrl: 'https://www.openstreetmap.org/copyright',
};

@Injectable({ providedIn: 'root' })
export class RegionMapApi {
  private readonly http = inject(HttpClient);
  private readonly regionsUrl = '/api/v1/regions';
  private readonly cache = new Map<string, RegionPins>();

  regions() { return this.http.get<MapRegion[]>(this.regionsUrl); }

  tiles() {
    return this.http.get<MapTiles>(this.regionsUrl + '/tiles').pipe(
      map(source => source?.template?.startsWith('https://') ? source : defaultTiles),
      catchError(() => of(defaultTiles)),
    );
  }

  map(slug: string, language: string, filters: MapQueryFilters = {}): Observable<RegionPins> {
    let params = new HttpParams().set('language', language);
    if (filters.category) params = params.set('category', filters.category);
    if (filters.minPrice != null && filters.minPrice > 0) params = params.set('minPrice', String(filters.minPrice));
    if (filters.maxPrice != null && filters.maxPrice > 0) params = params.set('maxPrice', String(filters.maxPrice));
    if (filters.guests != null && filters.guests > 0) params = params.set('guests', String(filters.guests));
    if (filters.bounds) {
      params = params
        .set('south', filters.bounds.south.toFixed(4))
        .set('west', filters.bounds.west.toFixed(4))
        .set('north', filters.bounds.north.toFixed(4))
        .set('east', filters.bounds.east.toFixed(4));
    }
    const cacheKey = `${slug}|${params.toString()}`;
    const cached = this.cache.get(cacheKey);
    if (cached) return of(cached);

    return this.http.get<RegionPins>(this.regionsUrl + '/' + encodeURIComponent(slug) + '/map', { params }).pipe(
      tap(res => {
        if (this.cache.size > 40) this.cache.clear();
        this.cache.set(cacheKey, res);
      }),
    );
  }

  point(id: string) { return this.http.get<PublicMapPoint | null>(this.pointUrl(id)); }
  savePoint(id: string, data: PublicMapPoint) { return this.http.put<void>(this.pointUrl(id), data); }
  removePoint(id: string) { return this.http.delete<void>(this.pointUrl(id)); }
  private pointUrl(id: string) { return '/api/v1/host/listings/' + encodeURIComponent(id) + '/map-point'; }
}
