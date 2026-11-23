import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { Component, DestroyRef, afterNextRender, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { I18nService } from '../core/i18n/i18n.service';

interface Entry {
  id: string; name?: string; title?: string; location: string; category: string;
  description: string; imageUrl?: string; status: string; nightlyRate?: number;
  unitPrice?: number; price?: number; commissionOverride?: number | null; galleryUrls?: string[] | null; guests?: number; durationMinutes?: number; pricing?: string;
}

@Component({
  imports: [CurrencyPipe, RouterLink, TranslatePipe],
  templateUrl: './catalog-admin.html',
  styleUrl: './catalog-admin.css',
})
export class CatalogAdmin {
  private readonly route = inject(ActivatedRoute);
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly experiences = this.route.snapshot.data['experience'] === true;
  protected readonly section = this.experiences ? 'experiences' : 'listings';
  protected readonly path = '/admin/' + this.section;
  protected readonly title = this.experiences ? 'experience.admin' : 'host.reviewTitle';
  private readonly api = '/api/v1' + this.path;
  protected readonly id = this.route.snapshot.paramMap.get('id');
  protected readonly rows = signal<Entry[]>([]);
  protected readonly offset = signal(0);
  protected readonly search = signal('');
  protected readonly statusFilter = signal('');
  protected readonly statuses = ['Draft', 'Pending', 'Published', 'Paused', 'Archived'];
  protected readonly more = signal(false);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly busy = signal(false);
  protected readonly actionFailed = signal(false);

  protected readonly confirmArchive = signal(false);
  protected readonly saved = signal(false);

  private get detailApi(): string {
    return '/api/v1/admin/catalog/' + this.section + '/' + encodeURIComponent(this.id ?? '');
  }

  constructor() { afterNextRender(() => this.load()); }

  protected load(offset = 0): void {
    this.loading.set(true);
    this.failed.set(false);
    if (!this.id) { this.read(offset); return; }
    this.http.get<Entry>(this.detailApi).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: row => { this.rows.set([row]); this.loading.set(false); },
      error: () => { this.failed.set(true); this.loading.set(false); },
    });
  }

  protected find(event: SubmitEvent, search: string, status: string): void {
    event.preventDefault();
    this.search.set(search.trim());
    this.statusFilter.set(status);
    this.load();
  }

  private read(offset: number): void {
    const params: Record<string, string | number> = { offset };
    this.offset.set(offset);
    if (this.search()) params['search'] = this.search();
    if (this.statusFilter()) params['status'] = this.statusFilter();
    this.http.get<Entry[]>('/api/v1/admin/catalog/' + this.section, { params })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: rows => {
          this.rows.set(rows.slice(0, 20));
          this.more.set(rows.length > 20 && offset < 10000);
          this.loading.set(false);
        },
        error: () => { this.failed.set(true); this.loading.set(false); },
      });
  }

  protected moderate(row: Entry): void {
    if (this.busy() || !['Pending', 'Published'].includes(row.status)) return;
    this.busy.set(true);
    this.actionFailed.set(false);
    this.http.put<Entry>(this.api + '/' + encodeURIComponent(row.id) + '/publication', row.status === 'Pending')
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: updated => { this.rows.update(rows => rows.map(item => ({ ...item, status: updated.status }))); this.busy.set(false); },
        error: () => { this.actionFailed.set(true); this.busy.set(false); },
      });
  }

  protected commissionPercent(rate: number): number { return Math.round(rate * 10000) / 100; }

  protected save(event: SubmitEvent): void {
    event.preventDefault();
    if (this.busy()) return;
    const data = new FormData(event.currentTarget as HTMLFormElement);
    this.mutate(this.http.put<Entry>(this.detailApi, {
      name: data.get('name'), location: data.get('location'),
      description: data.get('description'), price: Number(data.get('price')),
      commissionOverride: data.get('commission') ? Math.round(Number(data.get('commission')) * 100) / 10000 : null,
    }));
  }

  protected selectCover(photo: string): void {
    if (this.busy()) return;
    this.mutate(this.http.put<Entry>(this.detailApi + '/cover', JSON.stringify(photo), {
      headers: { 'Content-Type': 'application/json' },
    }));
  }

  protected upload(input: HTMLInputElement): void {
    const file = input.files?.[0];
    if (!file || this.busy()) return;
    const form = new FormData();
    form.append('image', file);
    input.value = '';
    this.mutate(this.http.post<Entry>(this.detailApi + '/image', form));
  }

  protected archive(): void {
    if (this.confirmArchive() && !this.busy())
      this.mutate(this.http.post<Entry>(this.detailApi + '/archive', {}));
  }

  private mutate(request: import('rxjs').Observable<Entry>): void {
    this.busy.set(true);
    this.actionFailed.set(false);
    this.saved.set(false);
    request.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: row => {
        this.rows.set([row]);
        this.confirmArchive.set(false);
        this.saved.set(true);
        this.busy.set(false);
      },
      error: () => { this.actionFailed.set(true); this.busy.set(false); },
    });
  }

  protected imageFailed(event: Event): void {
    (event.currentTarget as HTMLImageElement).hidden = true;
  }
}
