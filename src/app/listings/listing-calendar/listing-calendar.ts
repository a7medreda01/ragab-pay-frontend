import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { DatePicker } from '../../core/date-picker/date-picker';
import { ChangeDetectionStrategy, Component, DestroyRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { switchMap } from 'rxjs';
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
  private readonly http = inject(HttpClient);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly busy = signal(false);
  protected readonly error = signal('');
  protected readonly calendar = signal<Calendar | null>(null);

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
