import { Skeleton } from '../../shared/skeleton/skeleton';
import { CurrencyPipe } from '@angular/common';
import { HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { Payout, PayoutApi } from '../../core/bookings/payout-api';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

@Component({
  imports: [CurrencyPipe, FormsModule, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './payouts.html',
  styleUrls: ['../operations.css', './payouts.css'],
})
export class PayoutsPage {
  private readonly api = inject(PayoutApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly ar = computed(() => this.i18n.language() === 'ar');

  protected readonly rows = signal<Payout[]>([]);
  protected readonly tab = signal<'open' | 'closed' | 'all'>('open');
  protected readonly offset = signal(0);
  protected readonly status = signal('');
  protected readonly errorMsg = signal('');
  protected readonly busy = signal(false);
  protected readonly copiedId = signal('');

  protected notes: Record<string, string> = {};
  protected refs: Record<string, string> = {};

  protected readonly filteredRows = computed(() => {
    const mode = this.tab();
    return this.rows().filter(r => {
      const isOpen = r.state === 'Pending' || r.state === 'Processing';
      if (mode === 'open') return isOpen;
      if (mode === 'closed') return !isOpen;
      return true;
    });
  });

  protected readonly openCount = computed(() =>
    this.rows().filter(r => r.state === 'Pending' || r.state === 'Processing').length
  );

  constructor() { afterNextRender(() => this.load(0)); }

  protected load(offset: number): void {
    this.busy.set(true);
    this.errorMsg.set('');
    this.api.queue(offset, true).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.rows.set(rows);
        this.offset.set(offset);
        this.busy.set(false);
      },
      error: () => {
        this.errorMsg.set(this.ar() ? 'تعذر تحميل طلبات السحب.' : 'Could not load payout requests.');
        this.busy.set(false);
      },
    });
  }

  protected decide(item: Payout, approve: boolean): void {
    if (this.busy()) return;
    const note = (this.notes[item.id] ?? '').trim();
    const ref = (this.refs[item.id] ?? '').trim();

    if (!approve && !note) {
      this.errorMsg.set(this.ar() ? 'يرجى كتابة ملاحظة توضح سبب رفض طلب السحب.' : 'Please enter a note explaining the rejection reason.');
      return;
    }

    this.busy.set(true);
    this.status.set('');
    this.errorMsg.set('');

    this.api.review(item.id, approve, note, ref).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => {
        delete this.notes[item.id];
        delete this.refs[item.id];
        this.status.set(approve ? 'payout.state.Recorded' : 'payout.state.Rejected');
        this.load(this.offset());
      },
      error: (err: HttpErrorResponse) => {
        this.busy.set(false);
        this.errorMsg.set(err.error?.detail || err.error?.title || (this.ar() ? 'تعذر حفظ القرار.' : 'Could not save decision.'));
      },
    });
  }

  protected methodLabel(method: string): string {
    if (method === 'instapay') return this.ar() ? 'إنستاباي (InstaPay)' : 'InstaPay';
    if (method === 'bank') return this.ar() ? 'تحويل بنكي' : 'Bank transfer';
    if (method === 'vodafone') return this.ar() ? 'فودافون كاش' : 'Vodafone Cash';
    return this.ar() ? 'غير محدد' : 'Standard';
  }

  protected formatDate(iso: string): string {
    try {
      return new Intl.DateTimeFormat(this.ar() ? 'ar-EG' : 'en-EG', {
        timeZone: 'Africa/Cairo',
        dateStyle: 'medium',
        timeStyle: 'short',
      }).format(new Date(iso));
    } catch {
      return iso;
    }
  }

  protected async copyDest(id: string, text: string): Promise<void> {
    try {
      await navigator.clipboard.writeText(text);
      this.copiedId.set(id);
      setTimeout(() => { if (this.copiedId() === id) this.copiedId.set(''); }, 2000);
    } catch { /* ignore */ }
  }
}
