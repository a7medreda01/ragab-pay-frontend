import { DOCUMENT } from '@angular/common';
import { HttpClient } from '@angular/common/http';
import { computed, inject, Injectable, signal } from '@angular/core';
import { translations } from './translations';

@Injectable({ providedIn: 'root' })
export class I18nService {
  private static readonly storageKey = 'ragabpay.language';
  private readonly document = inject(DOCUMENT);
  private readonly http = inject(HttpClient);
  private readonly currentLanguage = signal<'ar' | 'en'>('ar');
  private readonly overrides = signal<Record<'ar' | 'en', Record<string, string>>>({ ar: {}, en: {} });
  private readonly requestVersion = { ar: 0, en: 0 };
  readonly language = this.currentLanguage.asReadonly();
  readonly direction = computed(() => this.currentLanguage() === 'ar' ? 'rtl' : 'ltr');

  setLanguage(language: 'ar' | 'en'): void {
    try { this.document.defaultView?.localStorage.setItem(I18nService.storageKey, language); }
    catch { /* The current page can still switch languages when storage is unavailable. */ }
    this.applyLanguage(language);
  }

  restoreLanguage(): void {
    let preference: string | null | undefined;
    try { preference = this.document.defaultView?.localStorage.getItem(I18nService.storageKey); }
    catch { /* Keep the default language when storage is unavailable. */ }
    this.applyLanguage(preference === 'en' ? 'en' : 'ar');
  }

  private applyLanguage(language: 'ar' | 'en'): void {
    this.currentLanguage.set(language);
    this.document.documentElement.lang = language;
    this.document.documentElement.dir = this.direction();
    this.refresh(language);
  }

  text(key: string): string {
    const language = this.currentLanguage();
    const source = translations[language];
    return Object.hasOwn(source, key) ? this.overrides()[language][key] ?? source[key] : key;
  }

  refresh(language = this.currentLanguage()): void {
    const version = ++this.requestVersion[language];
    this.http.get<Record<string, string>>('/api/v1/translations/' + language).subscribe({
      next: overrides => {
        if (version === this.requestVersion[language])
          this.overrides.update(current => ({ ...current, [language]: overrides }));
      },
      error: () => {},
    });
  }

  setOverride(language: 'ar' | 'en', key: string, text: string | null): void {
    this.requestVersion[language]++;
    this.overrides.update(current => {
      const entries = { ...current[language] };
      if (text === null) delete entries[key];
      else entries[key] = text;
      return { ...current, [language]: entries };
    });
  }
}
