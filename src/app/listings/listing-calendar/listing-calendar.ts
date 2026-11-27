import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { DatePicker } from '../../core/date-picker/date-picker';
import { ChangeDetectionStrategy, Component, DestroyRef, afterNextRender, computed, effect, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { switchMap } from 'rxjs';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

interface Calendar { unavailable: string[]; rates: { date: string; rate: number }[]; }

@Component({
  selector: 'app-listing-calendar',
  templateUrl: './listing-calendar.html',
  styleUrl: './listing-calendar.css',
  imports: [TranslatePipe, DatePicker],
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class ListingCalendar {
  readonly listingId = input.required<string>();
  readonly baseRate = input<number | null>(null);
  readonly weekendRate = input<number | null>(null);

  private readonly http = inject(HttpClient);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected get ar() { return this.i18n.language() === 'ar'; }
  protected readonly busy = signal(false);
  protected readonly error = signal('');
  protected readonly weekendDraft = signal<string>('');
  protected readonly weekendSaved = signal(false);
  protected readonly weekendBusy = signal(false);
  protected readonly calendar = signal<Calendar | null>(null);
  protected readonly viewMonth = signal(new Date(new Date().getFullYear(), new Date().getMonth(), 1));
  protected readonly selectedStart = signal('');
  protected readonly selectedEnd = signal('');
  protected readonly todayIso = new Date().toISOString().slice(0, 10);

  constructor() {
    effect(() => {
      const w = this.weekendRate();
      this.weekendDraft.set(w != null && w > 0 ? String(w) : '');
    });
    afterNextRender(() => this.loadMonth());
  }

  protected readonly monthLabel = computed(() =>
    this.viewMonth().toLocaleDateString(this.ar ? 'ar-EG' : 'en-US', { month: 'long', year: 'numeric' })
  );

  protected readonly daysGrid = computed(() => {
    const first = this.viewMonth();
    const year = first.getFullYear();
    const month = first.getMonth();
    const daysInMonth = new Date(year, month + 1, 0).getDate();
    const startOffset = first.getDay();
    const data = this.calendar();
    const unavail = new Set(data?.unavailable ?? []);
    const rateMap = new Map((data?.rates ?? []).map(r => [r.date, r.rate]));
    const weekendVal = this.weekendDraft() ? Number(this.weekendDraft()) : null;
    const cells: { iso: string; day: number; past: boolean; unavailable: boolean; weekend: boolean; rate?: number }[] = [];
    for (let i = 0; i < startOffset; i++) cells.push({ iso: '', day: 0, past: false, unavailable: false, weekend: false });
    for (let d = 1; d <= daysInMonth; d++) {
      const dateObj = new Date(year, month, d);
      const dow = dateObj.getDay();
      const isWeekend = dow === 5 || dow === 6;
      const iso = `${year}-${String(month + 1).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
      const customRate = rateMap.get(iso);
      const effectiveRate = customRate ?? (isWeekend && weekendVal && weekendVal > 0 ? weekendVal : undefined);
      cells.push({ iso, day: d, past: iso < this.todayIso, unavailable: unavail.has(iso), weekend: isWeekend, rate: effectiveRate });
    }
    return cells;
  });

  protected shiftMonth(delta: number): void {
    const cur = this.viewMonth();
    this.viewMonth.set(new Date(cur.getFullYear(), cur.getMonth() + delta, 1));
    this.loadMonth();
  }

  protected pickDay(iso: string): void {
    if (!iso) return;
    if (!this.selectedStart() || (this.selectedStart() && this.selectedEnd())) {
      this.selectedStart.set(iso);
      this.selectedEnd.set('');
    } else if (iso > this.selectedStart()) {
      this.selectedEnd.set(iso);
    } else {
      this.selectedStart.set(iso);
      this.selectedEnd.set('');
    }
  }

  protected saveWeekendRate(event: SubmitEvent): void {
    event.preventDefault();
    if (this.weekendBusy()) return;
    const raw = this.weekendDraft().trim();
    const val = raw ? Number(raw) : null;
    this.weekendBusy.set(true);
    this.weekendSaved.set(false);
    this.error.set('');
    this.http.put('/api/v1/host/listings/' + encodeURIComponent(this.listingId()) + '/weekend-rate', val)
      .pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
        next: () => {
          this.weekendBusy.set(false);
          this.weekendSaved.set(true);
          setTimeout(() => this.weekendSaved.set(false), 2500);
        },
        error: () => { this.weekendBusy.set(false); this.error.set('calendar.error'); },
      });
  }

  protected removeCustomDay(dateIso: string): void {
    if (this.busy()) return;
    const next = new Date(new Date(dateIso + 'T00:00:00Z').valueOf() + 86_400_000).toISOString().slice(0, 10);
    const base = '/api/v1/host/listings/' + encodeURIComponent(this.listingId()) + '/calendar';
    this.busy.set(true);
    this.http.delete(base + '/rates', { params: { start: dateIso, end: next } })
      .pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
        next: () => { this.busy.set(false); this.loadMonth(); },
        error: () => { this.busy.set(false); this.error.set('calendar.error'); },
      });
  }

  private loadMonth(): void {
    const first = this.viewMonth();
    const monthStart = `${first.getFullYear()}-${String(first.getMonth() + 1).padStart(2, '0')}-01`;
    const nextMonth = new Date(first.getFullYear(), first.getMonth() + 1, 1);
    const end = `${nextMonth.getFullYear()}-${String(nextMonth.getMonth() + 1).padStart(2, '0')}-01`;
    const start = monthStart < this.todayIso ? this.todayIso : monthStart;
    if (end <= start) { this.calendar.set({ unavailable: [], rates: [] }); return; }
    const base = '/api/v1/host/listings/' + encodeURIComponent(this.listingId()) + '/calendar';
    this.busy.set(true);
    this.http.get<Calendar>(base, { params: { start, end } }).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: result => { this.calendar.set(result); this.busy.set(false); },
      error: () => { this.busy.set(false); },
    });
  }

  protected submit(event: SubmitEvent): void {
    event.preventDefault();
    if (this.busy()) return;
    const fields = new FormData(event.currentTarget as HTMLFormElement);
    const start = String(fields.get('start'));
    const end = String(fields.get('end'));
    const rate = Number(fields.get('rate'));
    const action = (event.submitter as HTMLButtonElement | null)?.value;
    const base = '/api/v1/host/listings/' + encodeURIComponent(this.listingId()) + '/calendar';
    const params = { start, end };
    if (action === 'rate' && rate < 1) { this.error.set('calendar.rateRequired'); return; }
    this.error.set('');
    this.busy.set(true);
    const change = action === 'block' ? this.http.put(base + '/blocks', params)
      : action === 'unblock' ? this.http.delete(base + '/blocks', { params })
      : action === 'rate' ? this.http.put(base + '/rates', { ...params, rate })
      : action === 'removeRate' ? this.http.delete(base + '/rates', { params }) : null;
    const read = this.http.get<Calendar>(base, { params });
    (change ? change.pipe(switchMap(() => read)) : read).pipe(takeUntilDestroyed(this.destroyRef)).subscribe({
      next: result => { this.calendar.set(result); this.busy.set(false); },
      error: (error: HttpErrorResponse) => {
        this.error.set(error.status === 409 ? 'calendar.conflict' : 'calendar.error');
        this.busy.set(false);
      },
    });
  }
}
