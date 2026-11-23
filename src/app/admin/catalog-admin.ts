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
  unitPrice?: number; guests?: number; durationMinutes?: number; pricing?: string;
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
  protected readonly more = signal(false);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly busy = signal(false);
  protected readonly actionFailed = signal(false);

  constructor() { afterNextRender(() => this.load()); }

  protected load(offset = 0): void {
    this.loading.set(true);
    this.failed.set(false);
    this.read(offset);
  }

  private read(offset: number): void {
    this.http.get<Entry[]>(this.api, { params: this.experiences ? { offset } : {} })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: rows => {
          const page = this.experiences ? rows.slice(0, 20) : rows;
          const match = this.id ? page.filter(row => row.id === this.id) : page;
          if (this.id && !match.length && this.experiences && rows.length > 20 && offset < 10000) {
            this.read(offset + 20);
            return;
          }
          this.rows.set(match);
          this.offset.set(offset);
          this.more.set(this.experiences && rows.length > 20);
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
        next: updated => { this.rows.set([updated]); this.busy.set(false); },
        error: () => { this.actionFailed.set(true); this.busy.set(false); },
      });
  }

  protected imageFailed(event: Event): void {
    (event.currentTarget as HTMLImageElement).hidden = true;
  }
}
