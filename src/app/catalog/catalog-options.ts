import { Injectable, afterNextRender, inject, signal } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { I18nService } from '../core/i18n/i18n.service';
import { Icon } from '../core/icons/icon';

export interface CatalogOption {
  kind: string; slug: string; nameAr: string; nameEn: string;
  icon: ReturnType<Icon['name']>; groupSlug: string | null;
  sortOrder: number; isActive: boolean; isPopular: boolean;
}
@Injectable({providedIn:'root'})
export class CatalogOptions {
  readonly http = inject(HttpClient);
  readonly lang = inject(I18nService);
  readonly rows = signal<CatalogOption[]>([]);
  readonly failed = signal(false);
  constructor() { afterNextRender(() => this.reload()); }
  reload() { this.http.get<CatalogOption[]>('/api/v1/catalog-options').subscribe({
    next: rows => {this.rows.set(rows); this.failed.set(false);}, error: () => this.failed.set(true)
  }); }
  list(kind: string) { return this.rows().filter(row => row.kind === kind); }
  popularAmenities() { return this.list('amenity').filter(x => x.isPopular); }
  label(row: CatalogOption) { return this.lang.language() === 'ar' ? row.nameAr : row.nameEn; }
  name(kind: string, slug: string) { const row=this.list(kind).find(x=>x.slug===slug); return row ? this.label(row) : slug; }
}

