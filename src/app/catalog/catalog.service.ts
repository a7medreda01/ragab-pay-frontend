import { HttpClient, HttpParams } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import { Listing } from './listing';

export interface ListingSearch {
  amenities?: string;
  destination?: string;
  category?: string;
  guests?: number;
  minimumPrice?: number;
  maximumPrice?: number;
  checkIn?: string;
  checkOut?: string;
  sort?: 'newest' | 'price_asc' | 'price_desc';
  page?: number;
  pageSize?: number;
  language?: 'ar' | 'en';
}

export interface PagedListings {
  items: Listing[];
  page: number;
  pageSize: number;
  totalItems: number;
  totalPages: number;
}

@Injectable({ providedIn: 'root' })
export class CatalogService {
  private readonly http = inject(HttpClient);

  list(filters: ListingSearch = {}) {
    const values: ListingSearch = { language: 'ar', page: 1, pageSize: 24, ...filters };
    let params = new HttpParams();
    for (const [key, value] of Object.entries(values)) {
      if (value !== undefined && value !== null && value !== '') params = params.set(key, String(value));
    }
    return this.http.get<PagedListings>('/api/v1/listings', { params });
  }

  getById(id: string, language: 'ar' | 'en' = 'ar', includeReviews = true) {
    return this.http.get<Listing>(`/api/v1/listings/${encodeURIComponent(id)}`, { params: { language, includeReviews } });
  }
}
