import { ChangeDetectionStrategy, Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { CatalogOptions, CatalogOption } from '../catalog/catalog-options';
import { Icon, iconNames } from '../core/icons/icon';

@Component({
  imports: [FormsModule, Icon, RouterLink],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styleUrl: './operations.css',
  styles: [`
    .cs-header { margin-bottom: 16px; }
    .cs-subtitle { color: #64748b; margin: 4px 0 0; }
    .cs-tabs { display: flex; gap: 8px; margin-bottom: 18px; flex-wrap: wrap; }
    .cs-tabs button { display: inline-flex; align-items: center; gap: 8px; padding: 8px 16px; border-radius: 999px; border: 1px solid #cbd5e1; background: #fff; color: #334155; cursor: pointer; font-weight: 600; }
    .cs-tabs button[aria-pressed="true"] { background: #10375c; border-color: #10375c; color: #fff; }
    .cs-count { background: rgba(148,163,184,0.22); padding: 1px 8px; border-radius: 999px; font-size: 0.78rem; }
    .cs-layout { display: grid; grid-template-columns: 1fr 1fr; gap: 20px; align-items: start; }
    .cs-form-card, .cs-list-card { background: #fff; border: 1px solid #e2e8f0; border-radius: 16px; padding: 18px; }
    .cs-card-head { display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px; }
    .cs-card-head h2, .cs-list-card h2 { margin: 0 0 12px; font-size: 1.05rem; color: #0f2942; }
    .cs-form-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; margin-bottom: 14px; }
    .cs-form-grid label { display: flex; flex-direction: column; gap: 4px; font-size: 0.85rem; font-weight: 600; color: #334155; }
    .cs-form-grid input:not([type="checkbox"]) { padding: 8px 10px; border: 1px solid #cbd5e1; border-radius: 8px; font: inherit; }
    .cs-checkbox-label { flex-direction: row !important; align-items: center; gap: 8px !important; grid-column: 1 / -1; }
    .cs-icon-picker { margin-bottom: 14px; }
    .cs-field-label { display: block; font-size: 0.85rem; font-weight: 600; color: #334155; margin-bottom: 6px; }
    .cs-icon-grid { display: flex; flex-wrap: wrap; gap: 6px; max-height: 150px; overflow-y: auto; padding: 4px; border: 1px solid #e2e8f0; border-radius: 10px; }
    .cs-icon-btn { width: 34px; height: 34px; display: inline-flex; align-items: center; justify-content: center; border: 1px solid #cbd5e1; border-radius: 8px; background: #fff; color: #334155; cursor: pointer; }
    .cs-icon-btn.selected { background: #10375c; border-color: #10375c; color: #fff; }
    .cs-form-actions { display: flex; align-items: center; gap: 12px; }
    .cs-saved-msg { color: #047857; font-weight: 600; font-size: 0.88rem; }
    .cs-list { list-style: none; padding: 0; margin: 0; display: grid; gap: 8px; }
    .cs-list li { display: flex; justify-content: space-between; align-items: center; gap: 10px; padding: 10px 12px; border: 1px solid #e2e8f0; border-radius: 10px; }
    .cs-list li.inactive { opacity: 0.55; }
    .cs-item-main { display: flex; align-items: center; gap: 10px; }
    .cs-item-main small { display: block; color: #64748b; }
    .cs-item-actions { display: flex; gap: 6px; }
    .cs-small-btn { padding: 5px 10px !important; font-size: 0.8rem !important; }
    @media (max-width: 820px) { .cs-layout, .cs-form-grid { grid-template-columns: 1fr; } }
  `],
  template: `
<main class="operations admin-management catalog-settings-page">
  <a routerLink="/admin">{{ ar ? 'لوحة الإدارة' : 'Admin workspace' }}</a>
  <header class="cs-header">
    <div>
      <h1>{{ ar ? 'إعدادات الخدمات' : 'Service settings' }}</h1>
      <p class="cs-subtitle">{{ ar ? 'إدارة أنواع الخدمات ومميزاتها الظاهرة للمضيفين والضيوف.' : 'Manage service types and service features visible to hosts and guests.' }}</p>
    </div>
  </header>

  <nav class="cs-tabs" [attr.aria-label]="ar ? 'أقسام الخدمات' : 'Service sections'">
    @for (k of kinds; track k[0]) {
      <button type="button" (click)="selectKind(k[0])" [attr.aria-pressed]="kind() === k[0]">
        {{ ar ? k[1] : k[2] }}
        <span class="cs-count">{{ countFor(k[0]) }}</span>
      </button>
    }
  </nav>

  @if (message() && isError()) {
    <p class="cs-banner problem" role="status">{{ message() }}</p>
  }

  <div class="cs-layout">
    <section class="cs-form-card" [attr.aria-label]="editing() ? (ar ? 'تعديل عنصر' : 'Edit entry') : (ar ? 'إضافة عنصر جديد' : 'Add entry')">
      <div class="cs-card-head">
        <h2>{{ editing() ? (ar ? 'تعديل: ' + draft.nameAr : 'Edit: ' + draft.nameEn) : (ar ? 'إضافة عنصر جديد' : 'Add new entry') }}</h2>
        @if (editing()) {
          <button type="button" class="secondary cs-small-btn" (click)="start()">{{ ar ? 'إدخال جديد' : 'New entry' }}</button>
        }
      </div>

      <form (ngSubmit)="save()">
        <div class="cs-form-grid">
          <label>
            <span>{{ ar ? 'المعرّف الثابت (Slug)' : 'Slug' }}</span>
            <input name="slug" dir="ltr" [(ngModel)]="draft.slug" required maxlength="80" pattern="[a-z0-9-]+" [readonly]="editing()" [placeholder]="ar ? 'مثال: transfer' : 'e.g. transfer'">
          </label>
          <label>
            <span>{{ ar ? 'الاسم بالعربية' : 'Arabic name' }}</span>
            <input name="ar" [(ngModel)]="draft.nameAr" required maxlength="120">
          </label>
          <label>
            <span>{{ ar ? 'الاسم بالإنجليزية' : 'English name' }}</span>
            <input name="en" dir="ltr" [(ngModel)]="draft.nameEn" required maxlength="120">
          </label>
          <label>
            <span>{{ ar ? 'الترتيب' : 'Sort order' }}</span>
            <input name="order" type="number" [(ngModel)]="draft.sortOrder" min="0" max="999">
          </label>
          <label class="cs-checkbox-label">
            <input name="active" type="checkbox" [(ngModel)]="draft.isActive">
            <span>{{ ar ? 'نشط' : 'Active' }}</span>
          </label>
        </div>

        <div class="cs-icon-picker">
          <span class="cs-field-label">{{ ar ? 'الأيقونة أو صورة اللوجو (PNG)' : 'Icon or Logo Image (PNG)' }}</span>
          <div style="display:flex;align-items:center;gap:10px;margin-bottom:8px;">
            <label class="cs-btn-outline" style="cursor:pointer;display:inline-flex;align-items:center;gap:6px;">
              <i class="bi bi-upload"></i>
              <span>{{ ar ? 'رفع صورة أيقونة' : 'Upload icon image' }}</span>
              <input type="file" accept="image/png,image/webp,image/jpeg,image/svg+xml" hidden (change)="onIconFile($event)" />
            </label>
            @if (isImageIcon(draft.icon)) {
              <img [src]="draft.icon" alt="" width="36" height="36" style="object-fit:contain;border-radius:8px;background:#f5f6f8;padding:2px;" />
            }
          </div>
          <div class="cs-icon-grid">
            @for (ic of icons; track ic) {
              <button type="button" class="cs-icon-btn" [class.selected]="draft.icon === ic" (click)="draft.icon = ic" [title]="ic">
                <app-icon [name]="ic" />
              </button>
            }
          </div>
        </div>

        <div class="cs-form-actions">
          <button type="submit" [disabled]="saving()">{{ saving() ? (ar ? 'جارٍ الحفظ...' : 'Saving...') : (ar ? 'حفظ' : 'Save') }}</button>
          @if (message() && !isError()) {
            <span class="cs-saved-msg">{{ message() }}</span>
          }
        </div>
      </form>
    </section>

    <section class="cs-list-card">
      <h2>{{ ar ? 'العناصر الحالية' : 'Current entries' }}</h2>
      @if (items().length === 0) {
        <p class="empty">{{ ar ? 'لا توجد عناصر بعد.' : 'No entries yet.' }}</p>
      } @else {
        <ul class="cs-list">
          @for (item of items(); track item.slug) {
            <li [class.inactive]="!item.isActive">
              <div class="cs-item-main">
                @if (isImageIcon(item.icon)) {
                  <img [src]="item.icon" alt="" width="28" height="28" style="object-fit:contain;border-radius:6px;" />
                } @else {
                  <app-icon [name]="item.icon || 'sparkle'" />
                }
                <div>
                  <strong>{{ ar ? item.nameAr : item.nameEn }}</strong>
                  <small dir="ltr">{{ item.slug }}</small>
                </div>
              </div>
              <div class="cs-item-actions">
                <button type="button" class="secondary cs-small-btn" (click)="edit(item)">{{ ar ? 'تعديل' : 'Edit' }}</button>
                <button type="button" class="secondary cs-small-btn" (click)="toggle(item)">{{ item.isActive ? (ar ? 'إخفاء' : 'Hide') : (ar ? 'تفعيل' : 'Enable') }}</button>
              </div>
            </li>
          }
        </ul>
      }
    </section>
  </div>
</main>
  `,
})
export class ServiceSettings {
  private readonly catalog = inject(CatalogOptions);
  protected readonly ar = typeof document !== 'undefined' && document.documentElement.lang === 'ar';
  protected readonly kinds: readonly [string, string, string][] = [
    ['service', 'أنواع الخدمات', 'Service types'],
    ['service-feature', 'مميزات الخدمات', 'Service features'],
  ];
  protected readonly icons = iconNames;
  protected readonly kind = signal('service');
  protected readonly editing = signal(false);
  protected readonly saving = signal(false);
  protected readonly message = signal('');
  protected readonly isError = signal(false);
  protected draft!: CatalogOption;

  protected readonly items = computed(() => this.catalog.list(this.kind()));

  constructor() {
    this.draft = this.blank();
    this.catalog.reload();
  }

  protected countFor(k: string): number {
    return this.catalog.list(k).length;
  }

  protected selectKind(k: string): void {
    this.kind.set(k);
    this.start();
  }

  protected start(): void {
    this.editing.set(false);
    this.message.set('');
    this.draft = this.blank();
  }

  protected edit(item: CatalogOption): void {
    this.editing.set(true);
    this.message.set('');
    this.draft = { ...item };
  }

  protected isImageIcon(icon?: string | null): boolean {
    return !!icon && (icon.startsWith('data:image/') || icon.startsWith('http') || icon.startsWith('/'));
  }

  protected onIconFile(event: Event): void {
    const file = (event.target as HTMLInputElement).files?.[0];
    if (!file) return;
    this.saving.set(true);
    this.message.set('');
    this.isError.set(false);
    const form = new FormData();
    form.append('file', file);
    this.catalog.http.post<{ url: string }>('/api/v1/catalog-options/icon', form).subscribe({
      next: res => {
        this.draft = { ...this.draft, icon: res.url as any };
        this.saving.set(false);
        this.message.set(this.ar ? 'تم رفع الأيقونة، اضغط حفظ لتأكيد التعديل' : 'Icon uploaded, click Save');
      },
      error: () => {
        this.isError.set(true);
        this.saving.set(false);
        this.message.set(this.ar ? 'فشل رفع صورة الأيقونة' : 'Icon upload failed');
      },
    });
  }

  protected save(): void {
    if (!this.draft.slug.trim() || !this.draft.nameAr.trim() || !this.draft.nameEn.trim()) return;
    this.saving.set(true);
    this.message.set('');
    this.isError.set(false);
    this.catalog.http.put('/api/v1/catalog-options/' + this.kind() + '/' + encodeURIComponent(this.draft.slug), this.draft).subscribe({
      next: () => {
        this.catalog.reload();
        this.message.set(this.ar ? 'تم الحفظ بنجاح' : 'Saved successfully');
        if (!this.editing()) this.draft = this.blank();
        this.saving.set(false);
      },
      error: () => {
        this.isError.set(true);
        this.message.set(this.ar ? 'تعذر الحفظ. تحقق من المعرف والبيانات.' : 'Could not save entry.');
        this.saving.set(false);
      },
    });
  }

  protected toggle(item: CatalogOption): void {
    this.catalog.http.put('/api/v1/catalog-options/' + this.kind() + '/' + encodeURIComponent(item.slug), { ...item, isActive: !item.isActive }).subscribe({
      next: () => this.catalog.reload(),
      error: () => {
        this.isError.set(true);
        this.message.set(this.ar ? 'تعذر تحديث الحالة.' : 'Could not update status.');
      },
    });
  }

  private blank(): CatalogOption {
    return {
      kind: this.kind(),
      slug: '',
      nameAr: '',
      nameEn: '',
      icon: 'sparkle',
      groupSlug: null,
      isActive: true,
      isPopular: false,
      sortOrder: this.items().length + 1,
    };
  }
}
