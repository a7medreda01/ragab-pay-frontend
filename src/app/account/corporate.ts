import { Skeleton } from '../shared/skeleton/skeleton';
import { DatePicker } from '../core/date-picker/date-picker';
import { CurrencyPipe } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { AuthService } from '../core/auth/auth.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';

interface Invoice {
  id: string; billingMonth: string; from: string; throughExclusive: string; net: number; tax: number;
  paidAt: string | null; paymentReference: string | null;
}
interface Contract {
  id: string; companyName: string; listingId: string; start: string; end: string;
  workers: number; monthlyRate: number; monthlyTax: number; invoices: Invoice[];
}

@Component({
  imports: [RouterLink, TranslatePipe, CurrencyPipe, DatePicker, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './corporate.html',
  styleUrl: '../admin/operations.css',
})
export class Corporate {
  private readonly auth = inject(AuthService);
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  protected readonly finance = inject(ActivatedRoute).snapshot.data['finance'] === true;
  protected readonly mayCreate = this.finance && this.auth.hasRole('Admin');
  private readonly url = '/api/v1/' + (this.finance ? 'finance/' : '') + 'corporate/contracts';
  private requestId: string | null = null;
  protected readonly rows = signal<Contract[]>([]);
  protected readonly current = signal<Contract | null>(null);
  protected readonly busy = signal(true);
  protected readonly error = signal(false);
  protected readonly creating = signal(false);
  protected readonly offset = signal(0);
  protected readonly more = signal(false);

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset: number): void {
    this.busy.set(true);
    this.error.set(false);
    this.http.get<Contract[]>(this.url, { params: { offset } }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.rows.set(rows.slice(0, 20));
        this.offset.set(offset);
        this.more.set(rows.length > 20);
        this.busy.set(false);
      },
      error: () => this.fail(),
    });
  }

  protected details(id: string): void {
    this.busy.set(true);
    this.error.set(false);
    this.http.get<Contract>(this.url + '/' + id).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: row => { this.current.set(row); this.busy.set(false); },
      error: () => this.fail(),
    });
  }

  protected start(): void {
    this.requestId = crypto.randomUUID();
    this.creating.set(true);
    this.current.set(null);
  }

  protected create(event: SubmitEvent): void {
    event.preventDefault();
    if (!this.requestId || this.busy()) return;
    const data = Object.fromEntries(new FormData(event.currentTarget as HTMLFormElement));
    this.busy.set(true);
    this.error.set(false);
    this.http.post<Contract>(this.url, { ...data, requestId: this.requestId,
      workers: Number(data['workers']), monthlyRate: Number(data['monthlyRate']), monthlyTax: Number(data['monthlyTax']),
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: created => { this.creating.set(false); this.current.set(created); this.load(0); },
      error: () => this.fail(),
    });
  }

  protected record(event: SubmitEvent, contract: Contract, invoice: Invoice): void {
    event.preventDefault();
    if (this.busy() || !this.finance) return;
    const data = new FormData(event.currentTarget as HTMLFormElement);
    this.busy.set(true);
    this.error.set(false);
    this.http.post(this.url + '/' + contract.id + '/invoices/' + invoice.id + '/payment', {
      reference: data.get('reference'), amount: Number(data.get('amount')),
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => this.details(contract.id),
      error: () => this.fail(),
    });
  }

  private fail(): void { this.error.set(true); this.busy.set(false); }
}
