import { Skeleton } from '../shared/skeleton/skeleton';
import { DatePipe } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { ChangeDetectionStrategy, Component, computed, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { translations } from '../core/i18n/translations';

interface Revision { version: number; text: string | null; changedBy: string; changedAt: string; }

@Component({
  imports: [DatePipe, RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './translation-editor.html',
  styleUrl: './operations.css',
})
export class TranslationEditor {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly i18n = inject(I18nService);
  protected readonly language = signal<'ar' | 'en'>('ar');
  protected readonly filter = signal('');
  protected readonly key = signal('');
  protected readonly history = signal<Revision[]>([]);
  protected readonly original = computed(() => translations[this.language()][this.key()] ?? '');
  protected readonly keys = computed(() => {
    const filter = this.filter().trim().toLowerCase();
    const table = translations[this.language()];
    return Object.keys(table).filter(key => key.toLowerCase().includes(filter) ||
      table[key].toLowerCase().includes(filter)).sort();
  });
  protected readonly busy = signal(false);
  protected readonly loaded = signal(false);
  protected readonly message = signal('');
  protected readonly failed = signal(false);

  protected selectLanguage(language: string): void {
    this.language.set(language === 'en' ? 'en' : 'ar');
    this.select('');
  }

  protected select(key: string): void {
    this.key.set(key);
    this.loaded.set(false);
    this.history.set([]);
    this.show('');
    if (!key || !Object.hasOwn(translations[this.language()], key)) return;
    this.busy.set(true);
    this.http.get<Revision[]>(this.url() + '/history').pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => { this.history.set(rows); this.loaded.set(true); this.busy.set(false); },
      error: () => { this.busy.set(false); this.show('operations.failed', true); },
    });
  }

  protected save(text: string | null, event?: SubmitEvent): void {
    event?.preventDefault();
    if (!this.loaded() || this.busy()) return;
    if (text !== null) {
      text = text.trim();
      if (!text || !this.sameTokens(this.original(), text)) {
        this.show('translation.invalid', true);
        return;
      }
    }
    this.busy.set(true);
    this.show('');
    this.http.put<Revision>(this.url(), { version: this.history()[0]?.version ?? 0, text })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: row => {
          this.i18n.setOverride(this.language(), this.key(), row.text);
          this.history.update(rows => [row, ...rows].slice(0, 20));
          this.busy.set(false);
          this.show('translation.saved');
        },
        error: (response: HttpErrorResponse) => {
          this.busy.set(false);
          this.show(response.status === 409 ? 'policy.stale' : 'operations.failed', true);
        },
      });
  }

  private sameTokens(original: string, replacement: string): boolean {
    const tokens = (text: string) => (text.match(/\{\w+\}/g) ?? []).sort().join(',');
    return tokens(original) === tokens(replacement);
  }

  private url(): string { return '/api/v1/translations/' + this.language() + '/' + encodeURIComponent(this.key()); }
  private show(key: string, failed = false): void { this.message.set(key); this.failed.set(failed); }
}
