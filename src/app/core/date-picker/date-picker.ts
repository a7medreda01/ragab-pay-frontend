import {
  booleanAttribute, ChangeDetectionStrategy, Component, computed, ElementRef,
  inject, input, model, signal, viewChild,
} from '@angular/core';
import { ControlValueAccessor, NG_VALUE_ACCESSOR } from '@angular/forms';
import { Icon } from '../icons/icon';
import { I18nService } from '../i18n/i18n.service';
import { TranslatePipe } from '../i18n/translate.pipe';

const dayMilliseconds = 86_400_000;
const iso = (date: Date) => date.toISOString().slice(0, 10);
const parse = (date: string) => new Date(date + 'T00:00:00Z');
const moveDays = (date: string, days: number) => iso(new Date(parse(date).valueOf() + days * dayMilliseconds));
const monthStart = (date: string) => date.slice(0, 7) + '-01';
const sunday = '2024-01-07';

const cairoDate = new Intl.DateTimeFormat('en', {
  year: 'numeric', month: '2-digit', day: '2-digit', timeZone: 'Africa/Cairo', calendar: 'gregory',
});

export const cairoToday = () => {
  const parts = cairoDate.formatToParts(new Date());
  return ['year', 'month', 'day'].map(type => parts.find(part => part.type === type)!.value).join('-');
};

export const nextCalendarDay = (date: string) => moveDays(date, 1);

@Component({
  selector: 'app-date-picker',
  imports: [Icon, TranslatePipe],
  providers: [{ provide: NG_VALUE_ACCESSOR, useExisting: DatePicker, multi: true }],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './date-picker.html',
  styleUrl: './date-picker.css',
})
export class DatePicker implements ControlValueAccessor {
  readonly label = input.required<string>();
  readonly name = input('');
  readonly value = model('');
  readonly min = input('');
  readonly max = input('');
  readonly required = input(false, { transform: booleanAttribute });
  readonly disabled = input(false, { transform: booleanAttribute });
  readonly unavailable = input<string[]>([]);
  readonly allowUnavailable = input(false, { transform: booleanAttribute });
  readonly showAvailability = input(false, { transform: booleanAttribute });
  protected readonly unavailableSet = computed(() => new Set(this.unavailable()));
  protected readonly formDisabled = signal(false);
  private readonly dialog = viewChild<ElementRef<HTMLDialogElement>>('dialog');
  private readonly trigger = viewChild.required<ElementRef<HTMLButtonElement>>('trigger');
  private readonly i18n = inject(I18nService);
  private readonly locale = computed(() => this.i18n.language() === 'ar' ? 'ar-EG' : 'en-GB');
  private readonly weekStart = computed(() => this.i18n.language() === 'ar' ? 6 : 1);
  protected readonly today = signal(cairoToday());
  protected readonly month = signal(monthStart(this.today()));
  protected readonly focused = signal(this.today());
  protected readonly invalid = signal(false);
  protected readonly opened = signal(false);
  private change: (value: string) => void = () => {};
  private touch: () => void = () => {};

  protected readonly monthTitle = computed(() => this.format(this.month(), { month: 'long', year: 'numeric' }));
  protected readonly displayValue = computed(() => this.value()
    ? this.format(this.value(), { day: 'numeric', month: 'short', year: 'numeric' }) : '');
  protected readonly weekdays = computed(() => Array.from({ length: 7 }, (_, index) =>
    this.format(moveDays(sunday, this.weekStart() + index), { weekday: 'short' })));
  protected readonly days = computed(() => {
    const first = this.month();
    const blanks = (parse(first).getUTCDay() - this.weekStart() + 7) % 7;
    const firstCell = moveDays(first, -blanks);
    const number = new Intl.NumberFormat(this.locale());
    const label = this.formatter({ dateStyle: 'full' });
    return Array.from({ length: 42 }, (_, index) => {
      const date = moveDays(firstCell, index);
      return {
        date, inMonth: monthStart(date) === first,
        number: number.format(parse(date).getUTCDate()),
        label: label.format(parse(date)),
      };
    });
  });

  writeValue(value: string | null): void { this.value.set(value ?? ''); }
  registerOnChange(fn: (value: string) => void): void { this.change = fn; }
  registerOnTouched(fn: () => void): void { this.touch = fn; }
  setDisabledState(disabled: boolean): void { this.formDisabled.set(disabled); }

  protected open(): void {
    const dialog = this.dialog()?.nativeElement;
    if (!dialog || dialog.open) return;
    this.today.set(cairoToday());
    const start = this.clamp(this.value() || this.today());
    this.month.set(monthStart(start));
    this.focused.set(start);
    this.opened.set(true);
    dialog.showModal();
    this.focusDay();
  }

  protected close(): void { this.dialog()?.nativeElement.close(); }

  protected restoreFocus(): void {
    this.opened.set(false);
    this.touch();
    this.trigger().nativeElement.focus();
  }

  protected backdrop(event: MouseEvent): void {
    if (event.target === this.dialog()?.nativeElement) this.close();
  }

  protected showRequired(event: Event): void {
    event.preventDefault();
    this.invalid.set(true);
    const form = this.trigger().nativeElement.form;
    if (!form?.querySelector('app-date-picker dialog[open]')) this.open();
  }

  protected allowed(date: string): boolean {
    if (!((!this.min() || date >= this.min()) && (!this.max() || date <= this.max()))) return false;
    if (!this.allowUnavailable() && this.unavailableSet().has(date)) return false;
    return true;
  }

  protected canNavigate(direction: number): boolean {
    const target = this.shiftMonth(this.month(), direction);
    return (!this.min() || target >= monthStart(this.min())) &&
      (!this.max() || target <= monthStart(this.max()));
  }

  protected navigate(direction: number, focus = false): void {
    if (!this.canNavigate(direction)) return;
    const target = this.clamp(this.shiftMonth(this.focused(), direction));
    this.month.set(monthStart(target));
    this.focused.set(target);
    if (focus) this.focusDay();
  }

  protected select(date: string): void {
    if (date && !this.allowed(date)) return;
    this.value.set(date);
    this.change(date);
    this.invalid.set(false);
    this.close();
  }

  protected handleKeys(event: KeyboardEvent): void {
    const active = this.focused();
    const horizontal = this.i18n.direction() === 'rtl' ? -1 : 1;
    const weekOffset = (parse(active).getUTCDay() - this.weekStart() + 7) % 7;
    const offsets: Record<string, number> = {
      ArrowRight: horizontal, ArrowLeft: -horizontal, ArrowDown: 7, ArrowUp: -7,
      Home: -weekOffset, End: 6 - weekOffset,
    };
    if (event.key === 'PageUp' || event.key === 'PageDown') {
      event.preventDefault();
      this.navigate(event.key === 'PageUp' ? -1 : 1, true);
    } else if (Object.hasOwn(offsets, event.key)) {
      event.preventDefault();
      const target = this.clamp(moveDays(active, offsets[event.key]));
      this.month.set(monthStart(target));
      this.focused.set(target);
      this.focusDay();
    }
  }

  private clamp(date: string): string {
    if (this.min() && date < this.min()) return this.min();
    if (this.max() && date > this.max()) return this.max();
    return date;
  }

  private shiftMonth(date: string, direction: number): string {
    const target = parse(monthStart(date));
    target.setUTCMonth(target.getUTCMonth() + direction);
    const end = new Date(target);
    end.setUTCMonth(end.getUTCMonth() + 1, 0);
    target.setUTCDate(Math.min(parse(date).getUTCDate(), end.getUTCDate()));
    return iso(target);
  }

  private focusDay(): void {
    requestAnimationFrame(() => {
      const dialog = this.dialog()?.nativeElement;
      if (dialog?.open) {
        dialog.querySelector<HTMLButtonElement>(`button[data-date="${this.focused()}"]`)?.focus();
      }
    });
  }

  private format(date: string, options: Intl.DateTimeFormatOptions): string {
    return this.formatter(options).format(parse(date));
  }

  private formatter(options: Intl.DateTimeFormatOptions): Intl.DateTimeFormat {
    return new Intl.DateTimeFormat(this.locale(), { ...options, calendar: 'gregory', timeZone: 'UTC' });
  }
}
