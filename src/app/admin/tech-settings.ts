import { HttpClient } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, inject, signal } from '@angular/core';
import { I18nService } from '../core/i18n/i18n.service';

interface TechSettingsDto {
  aiProvider: 'cloudflare' | 'gemini';
  geminiConfigured: boolean;
  cloudflareConfigured: boolean;
}

@Component({
  selector: 'app-tech-settings',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <section class="operations tech-settings-page">
      <header class="tech-header">
        <h1>{{ i18n.language() === 'ar' ? 'إعدادات تقنية' : 'Technical settings' }}</h1>
        <p>{{ i18n.language() === 'ar' ? 'التبديل بين مزودي الذكاء الاصطناعي لمساعد البحث والمحادثة والصوت.' : 'Switch between AI providers for assistant chat, search, and voice.' }}</p>
      </header>

      @if (loading()) {
        <p class="tech-muted">{{ i18n.language() === 'ar' ? 'جاري التحميل...' : 'Loading...' }}</p>
      } @else {
        <div class="tech-card">
          <h2>{{ i18n.language() === 'ar' ? 'مزود مساعد الذكاء الاصطناعي (AI)' : 'AI Assistant Provider' }}</h2>
          <div class="tech-options">
            <label class="tech-option" [class.selected]="provider() === 'cloudflare'">
              <input type="radio" name="aiProvider" value="cloudflare" [checked]="provider() === 'cloudflare'" (change)="provider.set('cloudflare')" />
              <div>
                <strong>Cloudflare Workers AI</strong>
                <span>{{ cloudflareConfigured() ? (i18n.language() === 'ar' ? 'مفعل وجاهز (Llama + Whisper)' : 'Configured (Llama + Whisper)') : (i18n.language() === 'ar' ? 'غير مهيأ' : 'Not configured') }}</span>
              </div>
            </label>

            <label class="tech-option" [class.selected]="provider() === 'gemini'">
              <input type="radio" name="aiProvider" value="gemini" [checked]="provider() === 'gemini'" (change)="provider.set('gemini')" />
              <div>
                <strong>Google Gemini</strong>
                <span>{{ geminiConfigured() ? (i18n.language() === 'ar' ? 'مفعل وجاهز (النص + الصوت)' : 'Configured (Text + Voice)') : (i18n.language() === 'ar' ? 'غير مهيأ' : 'Not configured') }}</span>
              </div>
            </label>
          </div>

          <div class="tech-actions">
            <button type="button" class="tech-save" [disabled]="saving()" (click)="save()">
              {{ saving() ? (i18n.language() === 'ar' ? 'جاري الحفظ...' : 'Saving...') : (i18n.language() === 'ar' ? 'حفظ الإعدادات' : 'Save settings') }}
            </button>
            @if (notice()) { <span class="tech-notice">{{ notice() }}</span> }
            @if (error()) { <span class="tech-error">{{ error() }}</span> }
          </div>
        </div>
      }
    </section>
  `,
  styles: [`
    .tech-settings-page { max-width: 720px; margin: 1.25rem auto; padding: 1.25rem; }
    .tech-header h1 { margin: 0 0 .35rem; font-size: 1.35rem; color: var(--navy); }
    .tech-header p { margin: 0 0 1.2rem; color: var(--muted); font-size: .9rem; }
    .tech-card { background: #fff; border: 1px solid var(--line); border-radius: 16px; padding: 1.25rem; display: grid; gap: 1rem; }
    .tech-card h2 { margin: 0; font-size: 1.05rem; color: var(--navy); }
    .tech-options { display: grid; gap: .75rem; }
    .tech-option { display: flex; align-items: center; gap: .75rem; padding: .9rem 1rem; border: 1px solid var(--line); border-radius: 12px; cursor: pointer; transition: border-color .15s, background .15s; }
    .tech-option.selected { border-color: var(--blue); background: #f2f8fd; }
    .tech-option div { display: grid; gap: .2rem; }
    .tech-option span { font-size: .82rem; color: var(--muted); }
    .tech-actions { display: flex; align-items: center; gap: .85rem; flex-wrap: wrap; }
    .tech-save { min-height: 42px; padding: 0 1.2rem; border: 0; border-radius: 10px; background: var(--blue); color: #fff; font: inherit; font-weight: 650; cursor: pointer; }
    .tech-save:disabled { opacity: .6; cursor: wait; }
    .tech-notice { color: #166534; font-size: .88rem; font-weight: 600; }
    .tech-error { color: #b91c1c; font-size: .88rem; font-weight: 600; }
    .tech-muted { color: var(--muted); }
  `],
})
export class TechSettings {
  private readonly http = inject(HttpClient);
  protected readonly i18n = inject(I18nService);
  protected readonly loading = signal(true);
  protected readonly saving = signal(false);
  protected readonly provider = signal<'cloudflare' | 'gemini'>('cloudflare');
  protected readonly geminiConfigured = signal(false);
  protected readonly cloudflareConfigured = signal(false);
  protected readonly notice = signal('');
  protected readonly error = signal('');

  constructor() {
    afterNextRender(() => {
      this.http.get<TechSettingsDto>('/api/v1/admin/tech-settings').subscribe({
        next: res => {
          this.provider.set(res.aiProvider);
          this.geminiConfigured.set(res.geminiConfigured);
          this.cloudflareConfigured.set(res.cloudflareConfigured);
          this.loading.set(false);
        },
        error: () => {
          this.error.set(this.i18n.language() === 'ar' ? 'تعذر تحميل الإعدادات' : 'Failed to load settings');
          this.loading.set(false);
        },
      });
    });
  }

  protected save(): void {
    this.saving.set(true);
    this.notice.set('');
    this.error.set('');
    this.http.put<{ aiProvider: 'cloudflare' | 'gemini' }>('/api/v1/admin/tech-settings', { aiProvider: this.provider() }).subscribe({
      next: res => {
        this.provider.set(res.aiProvider);
        this.saving.set(false);
        this.notice.set(this.i18n.language() === 'ar' ? 'تم حفظ المزود بنجاح' : 'Provider saved');
      },
      error: () => {
        this.saving.set(false);
        this.error.set(this.i18n.language() === 'ar' ? 'تعذر حفظ الإعدادات' : 'Failed to save settings');
      },
    });
  }
}
