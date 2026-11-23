import { Skeleton } from '../shared/skeleton/skeleton';
import { afterNextRender, Component, DestroyRef, inject, signal } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { DatePipe } from '@angular/common';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { I18nService } from '../core/i18n/i18n.service';

interface KycRequest { id: string; email: string; firstName: string; lastName: string; documentType: string; submittedAtUtc: string; hasBackDocument: boolean; }
@Component({ imports: [DatePipe, RouterLink, TranslatePipe, Skeleton], templateUrl: './kyc.html', styleUrls: ['./operations.css', './kyc.css'] })
export class AdminKycPage {
  private readonly http = inject(HttpClient);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly requests = signal<KycRequest[]>([]);
  protected readonly documentUrls = signal<Record<string, string>>({});
  protected readonly busy = signal(false);
  protected readonly loading = signal(true);
  protected readonly error = signal(false);
  constructor() { afterNextRender(() => this.load()); this.destroyRef.onDestroy(() => Object.values(this.documentUrls()).forEach(URL.revokeObjectURL)); }
  protected load(): void { this.http.get<KycRequest[]>('/api/v1/admin/kyc').subscribe({ next: items => { this.requests.set(items); this.loading.set(false); }, error: () => { this.error.set(true); this.loading.set(false); } }); }
  protected show(item: KycRequest, side: 'front' | 'back'): void {
    const key = `${item.id}-${side}`;
    if (this.documentUrls()[key]) return;
    this.http.get(`/api/v1/admin/kyc/${item.id}/documents/${side}`, { responseType: 'blob' }).subscribe({ next: blob => this.documentUrls.update(value => ({ ...value, [key]: URL.createObjectURL(blob) })), error: () => this.error.set(true) });
  }
  protected review(item: KycRequest, approve: boolean): void {
    this.busy.set(true);
    this.http.put(`/api/v1/admin/kyc/${item.id}/review`, { approve }).subscribe({ next: () => { this.busy.set(false); this.load(); }, error: () => { this.busy.set(false); this.error.set(true); } });
  }
}
