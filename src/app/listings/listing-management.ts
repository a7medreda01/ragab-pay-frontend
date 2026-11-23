import { Skeleton } from '../shared/skeleton/skeleton';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, Component, inject, signal } from '@angular/core';
import { ActivatedRoute, RouterLink } from '@angular/router';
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
  guests: number;
  imageUrl: string;
  status: string;
}

@Component({
  imports: [RouterLink, TranslatePipe, ListingCalendar, OfferSetting, MapPoint, ListingWizard, Skeleton],
  templateUrl: './listing-management.html',
  styleUrls: ['./listing-management.css', '../admin/operations.css'],
})
export class ListingManagement {
  private readonly http = inject(HttpClient);
  protected readonly admin = inject(ActivatedRoute).snapshot.data['admin'] === true;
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
    afterNextRender(() => this.load());
  }

  protected load() {
    this.http.get<ManagedListing[]>(this.endpoint).subscribe({
      next: rows => { this.rows.set(rows); this.ready.set(true); this.error.set(''); },
      error: error => { this.ready.set(true); this.error.set(error.status === 401 ? 'host.loginRequired' : 'host.loadError'); },
    });
  }

  protected save(event: SubmitEvent) {
    event.preventDefault();
    const form = event.currentTarget as HTMLFormElement;
    const fields = Object.fromEntries(new FormData(form));
    const input = { ...fields, nightlyRate: Number(fields['nightlyRate']), guests: Number(fields['guests']) };
    const current = this.editing();
    if (!current) return;
    this.busy.set(true);
    this.http.put(this.endpoint + '/' + current.id, input).subscribe({
      next: () => { this.editing.set(null); this.busy.set(false); this.load(); },
      error: () => { this.busy.set(false); this.error.set('host.saveError'); },
    });
  }

  protected create(input: ListingDraft): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.http.post(this.endpoint, input).subscribe({
      next: () => { this.creating.set(false); this.busy.set(false); this.load(); },
      error: () => { this.busy.set(false); this.error.set('host.saveError'); },
    });
  }

  protected moderate(row: ManagedListing) {
    this.busy.set(true);
    this.http.put(this.endpoint + '/' + row.id + '/publication', row.status !== 'Published', {
      headers: { 'X-Ragab-Action': 'publication' },
    }).subscribe({
      next: () => { this.busy.set(false); this.load(); },
      error: () => { this.busy.set(false); this.error.set('host.statusError'); },
    });
  }

  protected uploadImage(row: ManagedListing, event: Event): void {
    const file = (event.target as HTMLInputElement).files?.[0];
    if (!file) return;
    const form = new FormData(); form.append('image', file);
    this.busy.set(true);
    this.http.post(this.endpoint + '/' + row.id + '/image', form).subscribe({
      next: () => { this.busy.set(false); this.load(); },
      error: () => { this.busy.set(false); this.error.set('host.imageError'); },
    });
  }
}
