import { CurrencyPipe } from '@angular/common';
import { firstValueFrom } from 'rxjs';
import { CatalogOptions } from '../catalog/catalog-options';
import { Icon } from '../core/icons/icon';
import { amenityIcons } from '../catalog/listing-features/listing-features';
import { I18nService } from '../core/i18n/i18n.service';
import { Skeleton } from '../shared/skeleton/skeleton';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, Component, computed, inject, signal } from '@angular/core';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { ListingCalendar } from './listing-calendar/listing-calendar';
import { OfferSetting } from './offer-setting/offer-setting';
import { MapPoint } from './map-point/map-point';
import { ListingDraft, ListingWizard } from './listing-wizard';

interface ManagedListing {
  id: string;
  name: string;
  location: string;
  category: string;
  description: string;
  nightlyRate: number;
  weekendNightlyRate?: number | null;
  weeklyRate?: number | null;
  monthlyRate?: number | null;
  yearlyRate?: number | null;
  defaultPricePeriod?: 'Night' | 'Week' | 'Month' | 'Year';
  guests: number;
  imageUrl: string;
  status: string;
  amenities?: string[];
  nameEn?: string;
  descriptionEn?: string;
  privacyType?: string;
  bedrooms?: number;
  beds?: number;
  bathrooms?: number;
  address?: string;
  regionSlug?: string;
  galleryUrls?: string[];
}

@Component({
  imports: [Icon, RouterLink, TranslatePipe, ListingCalendar, OfferSetting, MapPoint, ListingWizard, Skeleton, CurrencyPipe],
  templateUrl: './listing-management.html',
  styleUrls: ['./listing-management.css', '../admin/operations.css'],
})
export class ListingManagement {
  protected readonly settings = inject(CatalogOptions);
  private readonly http = inject(HttpClient);
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);
  protected readonly admin = this.route.snapshot.data['admin'] === true;
  protected readonly editor = this.route.snapshot.data['editor'] === true;
  protected readonly detail = this.route.snapshot.data["detail"] === true;
  private readonly listingId = this.route.snapshot.paramMap.get('id');
  protected readonly privacyLabels = [['entire','مسكن كامل','Entire home'],['private','غرفة خاصة','Private room'],['shared','غرفة مشتركة','Shared room']];
  protected readonly capacityFields = [
    {key:'bedrooms',label:['غرف النوم','Bedrooms']},
    {key:'beds',label:['الأسرّة','Beds']},
    {key:'bathrooms',label:['الحمامات','Bathrooms']},
  ] as const;
  protected readonly stepLabels = [['التفاصيل','Details'],['الصور','Photos'],['الموقع','Location'],['الأسعار والتواريخ','Pricing & Dates']];
  protected exitEditor() { this.router.navigate(['/host/listings']); }
  protected readonly editorStep = signal(0);
  protected readonly detailTab = signal<'overview' | 'calendar' | 'location' | 'offers'>('overview');
  protected readonly statusFilter = signal('');
  protected readonly filteredRows = computed(() => {
    const f = this.statusFilter();
    return f ? this.rows().filter(r => r.status === f) : this.rows();
  });
  private readonly endpoint = '/api/v1/' + (this.admin ? 'admin' : 'host') + '/listings';
  protected readonly rows = signal<ManagedListing[]>([]);
  protected readonly editing = signal<ManagedListing | null>(null);
  protected readonly creating = signal(false);
  protected readonly ready = signal(false);
  protected readonly busy = signal(false);
  protected readonly error = signal('');
  protected readonly labels: Partial<Record<string, string>> = {
    Published: 'status.Published', Pending: 'status.Pending', Paused: 'status.Paused', Draft: 'status.Draft',
  };

  constructor() {
    afterNextRender(() => {
      if (this.editor && !this.listingId) {
        this.creating.set(true);
        this.ready.set(true);
      } else this.load();
    });
  }

  protected readonly i18n = inject(I18nService);
  protected icons = amenityIcons;
  protected options = Object.keys(amenityIcons);
  protected query = '';
  protected selected = new Set<string>();
  protected photos: string[] = [];
  protected edit(row: ManagedListing) {
    this.editing.set(row);
    this.query = '';
    this.selected = new Set(row.amenities);
    this.photos = [...new Set([row.imageUrl, ...(row.galleryUrls ?? [])])].filter(url => url && !url.endsWith('listing-fallback.svg'));
  }
  protected archive(row: ManagedListing) {
    if (!confirm(this.i18n.language() === 'ar' ? 'حذف الوحدة «' + row.name + '»؟' : 'Remove ' + row.name + '?')) return;
    this.busy.set(true);
    this.http.delete(this.endpoint + '/' + row.id).subscribe({
      next: () => { this.busy.set(false); if (this.detail) this.exitEditor(); else this.load(); },
      error: () => { this.busy.set(false); this.error.set('host.saveError'); }
    });
  }

  protected cityLabel(row: ManagedListing) {
    const city = this.settings.list('city').find(option => option.slug === row.regionSlug);
    return city ? this.settings.label(city) : row.location;
  }

  protected moveEditor(step: number, form: HTMLFormElement) {
    if (this.editorStep() === 0 && !form.reportValidity()) return;
    this.editorStep.set(step);
  }

  protected load() {
    this.http.get<ManagedListing[]>(this.endpoint).subscribe({
      next: rows => { this.rows.set(this.listingId ? rows.filter(row => row.id === this.listingId) : rows); this.ready.set(true); this.error.set('');
        if (this.editor && this.listingId && !this.editing()) {
          const row = rows.find(item => item.id === this.listingId);
          if (row && ['Draft','Paused','Pending'].includes(row.status)) this.edit(row);
          else this.error.set('host.loadError');
        } },
      error: error => { this.ready.set(true); this.error.set(error.status === 401 ? 'host.loginRequired' : 'host.loadError'); },
    });
  }

  protected saveFlexiblePricing(event: SubmitEvent, row: ManagedListing): void {
    event.preventDefault();
    if (this.busy()) return;
    const fields = Object.fromEntries(new FormData(event.currentTarget as HTMLFormElement));
    const input = {
      name: row.name,
      nameEn: row.nameEn,
      location: row.location,
      category: row.category,
      description: row.description,
      descriptionEn: row.descriptionEn,
      nightlyRate: row.nightlyRate,
      weekendNightlyRate: row.weekendNightlyRate ?? null,
      weeklyRate: fields['weeklyRate'] ? Number(fields['weeklyRate']) : null,
      monthlyRate: fields['monthlyRate'] ? Number(fields['monthlyRate']) : null,
      yearlyRate: fields['yearlyRate'] ? Number(fields['yearlyRate']) : null,
      defaultPricePeriod: String(fields['defaultPricePeriod'] || 'Night'),
      guests: row.guests,
      regionSlug: row.regionSlug,
      address: row.address,
      privacyType: row.privacyType,
      bedrooms: row.bedrooms,
      beds: row.beds,
      bathrooms: row.bathrooms,
      amenities: row.amenities,
      galleryUrls: row.galleryUrls,
    };
    this.busy.set(true);
    this.http.put<ManagedListing>(`/api/v1/host/listings/${encodeURIComponent(row.id)}`, input)
      .subscribe({
        next: updated => {
          this.rows.update(rows => rows.map(x => x.id === updated.id ? updated : x));
          this.busy.set(false);
        },
        error: () => this.busy.set(false),
      });
  }

  protected save(event: SubmitEvent) {
    event.preventDefault();
    const form = event.currentTarget as HTMLFormElement;
    const fields = Object.fromEntries(new FormData(form));
    const city = this.settings.list('city').find(x=>x.slug===fields['regionSlug']);
    const input = { ...fields, privacyType: fields['privacyType'] || null, location: city?.nameAr ?? this.editing()?.location, locationEn: city?.nameEn, amenities: [...this.selected], galleryUrls: this.photos, bedrooms: fields['bedrooms'] ? Number(fields['bedrooms']) : null, beds: fields['beds'] ? Number(fields['beds']) : null, bathrooms: fields['bathrooms'] ? Number(fields['bathrooms']) : null, nightlyRate: Number(fields['nightlyRate']), weekendNightlyRate: fields['weekendNightlyRate'] ? Number(fields['weekendNightlyRate']) : null, weeklyRate: fields['weeklyRate'] ? Number(fields['weeklyRate']) : null, monthlyRate: fields['monthlyRate'] ? Number(fields['monthlyRate']) : null, yearlyRate: fields['yearlyRate'] ? Number(fields['yearlyRate']) : null, defaultPricePeriod: String(fields['defaultPricePeriod'] || 'Night'), guests: Number(fields['guests']) };
    const current = this.editing();
    if (!current) return;
    this.busy.set(true);
    this.http.put(this.endpoint + '/' + current.id, input).subscribe({
      next: () => { this.busy.set(false); this.router.navigate(['/host/listings', current.id]); },
      error: () => { this.busy.set(false); this.error.set('host.saveError'); },
    });
  }

  protected create(input: ListingDraft): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.http.post<ManagedListing>(this.endpoint, input).subscribe({
      next: row => { this.edit(row); this.creating.set(false); this.busy.set(false); this.editorStep.set(1); },
      error: () => { this.busy.set(false); this.error.set('host.saveError'); },
    });
  }

  protected moderate(row: ManagedListing) {
    this.busy.set(true);
    this.http.put(this.endpoint + '/' + row.id + '/publication', !['Published', 'Pending'].includes(row.status), {
      headers: { 'X-Ragab-Action': 'publication' },
    }).subscribe({
      next: () => { this.busy.set(false); this.load(); },
      error: () => { this.busy.set(false); this.error.set('host.statusError'); },
    });
  }

  protected pauseAndEdit(row: ManagedListing) {
    if (this.busy()) return;
    this.busy.set(true);
    this.http.put(this.endpoint + '/' + row.id + '/publication', false, {
      headers: { 'X-Ragab-Action': 'publication' },
    }).subscribe({
      next: () => { this.busy.set(false); this.router.navigate(['/host/listings', row.id, 'edit']); },
      error: () => { this.busy.set(false); this.error.set('host.statusError'); },
    });
  }

  protected async uploadImages(row: ManagedListing, picker: HTMLInputElement) {
    if (this.busy()) return;
    const files = Array.from(picker.files ?? []);
    picker.value = '';
    if (!files.length) return;
    this.busy.set(true);
    this.error.set('');
    try {
      for (const file of files) {
        if (this.photos.length >= 32) throw new Error('Gallery limit');
        const bitmap = await createImageBitmap(file);
        const canvas = document.createElement('canvas');
        const scale = Math.min(1, 2048 / Math.max(bitmap.width, bitmap.height));
        canvas.width = Math.max(1, Math.round(bitmap.width * scale));
        canvas.height = Math.max(1, Math.round(bitmap.height * scale));
        const context = canvas.getContext('2d');
        if (!context) { bitmap.close(); throw new Error('Image conversion unavailable'); }
        context.fillStyle = '#fff';
        context.fillRect(0, 0, canvas.width, canvas.height);
        context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
        bitmap.close();
        const image = await new Promise<Blob | null>(resolve => canvas.toBlob(resolve, 'image/jpeg', .86));
        if (!image) throw new Error('Unsupported image');
        const data = new FormData();
        data.append('image', image, 'listing.jpg');
        const updated = await firstValueFrom(this.http.post<ManagedListing>(this.endpoint + '/' + row.id + '/image', data));
        const uploaded = updated.galleryUrls?.at(-1);
        if (uploaded && !this.photos.includes(uploaded)) this.photos = [...this.photos, uploaded];
      }
    } catch { this.error.set('host.imageError'); }
    finally { this.busy.set(false); }
  }
}

