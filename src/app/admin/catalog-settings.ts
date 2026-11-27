import { ChangeDetectionStrategy, Component, ElementRef, afterNextRender, computed, inject, signal, viewChild } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { CatalogOptions, CatalogOption } from '../catalog/catalog-options';
import { Icon, iconNames } from '../core/icons/icon';
import { loadLeaflet } from '../core/maps/load-leaflet';
import type { Map as LeafletMap, Marker as LeafletMarker } from 'leaflet';

@Component({
  imports: [FormsModule, Icon, RouterLink],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styleUrl: './operations.css',
  template: `
<main class="operations admin-management catalog-settings-page">
  <a routerLink="/admin">{{ ar ? 'لوحة الإدارة' : 'Admin workspace' }}</a>
  <header class="cs-header">
    <div>
      <h1>{{ ar ? 'كتالوج الإقامات والخدمات' : 'Catalog settings' }}</h1>
      <p class="cs-subtitle">{{ ar ? 'إدارة المرافق، التصنيفات، المدن، وأنواع الإقامات والخدمات الظاهرة للمضيفين والضيوف.' : 'Manage amenities, categories, cities, property types, and service types.' }}</p>
    </div>
  </header>

  <nav class="cs-tabs" [attr.aria-label]="ar ? 'أقسام الكتالوج' : 'Catalog sections'">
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
        <h2>{{ editing() ? (ar ? 'تعديل: ' + (ar ? draft.nameAr : draft.nameEn) : 'Edit: ' + draft.nameEn) : (ar ? 'إضافة عنصر جديد' : 'Add new entry') }}</h2>
        @if (editing()) {
          <button type="button" class="secondary cs-small-btn" (click)="start()">{{ ar ? 'إدخال جديد' : 'New entry' }}</button>
        }
      </div>

      <form (ngSubmit)="save()">
        <div class="cs-form-grid">
          <label>
            <span>{{ ar ? 'المعرّف الثابت (Slug)' : 'Slug' }}</span>
            <input name="slug" dir="ltr" [(ngModel)]="draft.slug" required maxlength="80" pattern="[a-z0-9-]+" [readonly]="editing()" [placeholder]="ar ? 'مثال: sea-view' : 'e.g. sea-view'">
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
            <span>{{ ar ? 'الأيقونة' : 'Icon' }}</span>
            <details class="cs-icon-dropdown" #iconMenu>
              <summary class="cs-icon-trigger">
                <span class="cs-icon-preview"><app-icon [name]="draft.icon" /></span>
                <span>{{ draft.icon }}</span>
              </summary>
              <div class="cs-icon-menu">
                @for (i of icons; track i) {
                  <button type="button" class="cs-icon-option" [class.active]="draft.icon === i"
                    (click)="draft.icon = i; iconMenu.open = false">
                    <app-icon [name]="i" />
                    <span>{{ i }}</span>
                  </button>
                }
              </div>
            </details>
          </label>

          @if (kind() === 'amenity') {
            <label>
              <span>{{ ar ? 'التصنيف' : 'Group' }}</span>
              <select [(ngModel)]="draft.groupSlug" required name="group">
                <option [ngValue]="null" disabled>{{ ar ? 'اختر التصنيف' : 'Select group' }}</option>
                @for (g of groups(); track g.slug) { <option [value]="g.slug">{{ catalog.label(g) }}</option> }
              </select>
            </label>
          }

          <label>
            <span>{{ ar ? 'الترتيب' : 'Sort order' }}</span>
            <input type="number" name="order" [(ngModel)]="draft.sortOrder" required>
          </label>
        @if (kind() === 'city') {
          <label>
            <span>{{ ar ? 'موقع المنطقة على الخريطة' : 'Region map location' }}</span>
            <button type="button" class="secondary cs-map-trigger" (click)="openCityMap()">
              <app-icon name="map" />
              <span>{{ ar ? 'تحديد الموقع على الخريطة' : 'Pick location on map' }}</span>
              @if (cityLat !== null && cityLng !== null) {
                <small dir="ltr">({{ cityLat.toFixed(3) }}, {{ cityLng.toFixed(3) }})</small>
              }
            </button>
          </label>
        }
        </div>

        <div class="cs-toggles">
          <label class="cs-switch">
            <input type="checkbox" name="active" [(ngModel)]="draft.isActive">
            <span>{{ ar ? 'نشط (ظاهر في الموقع)' : 'Active (visible)' }}</span>
          </label>
          @if (kind() === 'amenity') {
            <label class="cs-switch">
              <input type="checkbox" name="popular" [(ngModel)]="draft.isPopular">
              <span>{{ ar ? 'مميز (أولوية في الفلاتر)' : 'Featured / Popular' }}</span>
            </label>
          }
        </div>

        <div class="actions cs-form-actions">
          <button type="submit" [class.is-saved]="saved()" [disabled]="busy()">{{ saved() ? (ar ? '✓ تم الحفظ' : '✓ Saved') : (editing() ? (ar ? 'حفظ التعديلات' : 'Save changes') : (ar ? 'إضافة العنصر' : 'Add entry')) }}</button>
          @if (editing()) {
            <button type="button" class="secondary" [disabled]="busy()" (click)="start()">{{ ar ? 'إلغاء' : 'Cancel' }}</button>
          }
        </div>
      </form>
    </section>

    @if (cityMapOpen()) {
      <div class="cs-modal-backdrop" (click)="closeCityMap()">
        <div class="cs-modal-card" (click)="$event.stopPropagation()">
          <div class="cs-map-head">
            <span>{{ ar ? 'اضغط على الخريطة أو اسحب الدبوس لتحديد الموقع' : 'Click map or drag pin to set location' }}</span>
            <button type="button" class="secondary cs-small-btn" (click)="closeCityMap()">{{ ar ? 'تم' : 'Done' }}</button>
          </div>
          <div #cityMap class="cs-city-map"></div>
        </div>
      </div>
    }

    <section class="cs-list-card">
      <div class="cs-toolbar">
        <input type="search" [value]="search()" (input)="search.set($any($event.target).value)" [placeholder]="ar ? 'ابحث بالاسم أو المعرّف...' : 'Search by name or slug...'">
        @if (kind() === 'amenity') {
          <select [value]="groupFilter()" (change)="groupFilter.set($any($event.target).value)">
            <option value="">{{ ar ? 'كل التصنيفات' : 'All groups' }}</option>
            @for (g of groups(); track g.slug) { <option [value]="g.slug">{{ catalog.label(g) }}</option> }
          </select>
        }
        <select [value]="activeFilter()" (change)="activeFilter.set($any($event.target).value)">
          <option value="">{{ ar ? 'كل الحالات' : 'All statuses' }}</option>
          <option value="active">{{ ar ? 'نشط فقط' : 'Active only' }}</option>
          <option value="inactive">{{ ar ? 'معطل فقط' : 'Disabled only' }}</option>
        </select>
      </div>

      @if (kind() === 'amenity' && !groupFilter()) {
        @for (group of groupedAmenities(); track group.slug) {
          <div class="cs-group-block">
            <h3 class="cs-group-title"><app-icon [name]="group.icon" /> {{ catalog.label(group) }} <span>({{ group.items.length }})</span></h3>
            <div class="cs-items-grid">
              @for (row of group.items; track row.slug) {
                <article class="cs-item-card" [class.cs-selected]="editing() && draft.slug === row.slug" [class.cs-inactive]="!row.isActive">
                  <div class="cs-item-main">
                    <span class="cs-item-icon"><app-icon [name]="row.icon" /></span>
                    <div>
                      <strong>{{ catalog.label(row) }}</strong>
                      <small dir="ltr">{{ row.slug }} · #{{ row.sortOrder }}</small>
                    </div>
                  </div>
                  <div class="cs-item-meta">
                    @if (row.isPopular) { <span class="cs-badge cs-badge-popular">{{ ar ? 'مميز' : 'Popular' }}</span> }
                    <span class="cs-badge" [class.cs-badge-active]="row.isActive">{{ row.isActive ? (ar ? 'نشط' : 'Active') : (ar ? 'معطل' : 'Disabled') }}</span>
                  </div>
                  <div class="cs-item-actions">
                    <button type="button" class="secondary cs-small-btn" (click)="edit(row)">{{ ar ? 'تعديل' : 'Edit' }}</button>
                    <button type="button" class="secondary cs-small-btn" [disabled]="busy()" (click)="toggleActive(row)">{{ row.isActive ? (ar ? 'تعطيل' : 'Disable') : (ar ? 'تفعيل' : 'Enable') }}</button>
                  </div>
                </article>
              }
            </div>
          </div>
        } @empty { <p class="cs-empty">{{ ar ? 'لا توجد عناصر مطابقة.' : 'No matching entries.' }}</p> }
      } @else {
        <div class="cs-items-grid">
          @for (row of filteredRows(); track row.kind + row.slug) {
            <article class="cs-item-card" [class.cs-selected]="editing() && draft.slug === row.slug" [class.cs-inactive]="!row.isActive">
              <div class="cs-item-main">
                <span class="cs-item-icon"><app-icon [name]="row.icon" /></span>
                <div>
                  <strong>{{ catalog.label(row) }}</strong>
                  <small dir="ltr">{{ row.slug }} · #{{ row.sortOrder }}</small>
                </div>
              </div>
              <div class="cs-item-meta">
                @if (row.isPopular) { <span class="cs-badge cs-badge-popular">{{ ar ? 'مميز' : 'Popular' }}</span> }
                <span class="cs-badge" [class.cs-badge-active]="row.isActive">{{ row.isActive ? (ar ? 'نشط' : 'Active') : (ar ? 'معطل' : 'Disabled') }}</span>
              </div>
              <div class="cs-item-actions">
                <button type="button" class="secondary cs-small-btn" (click)="edit(row)">{{ ar ? 'تعديل' : 'Edit' }}</button>
                <button type="button" class="secondary cs-small-btn" [disabled]="busy()" (click)="toggleActive(row)">{{ row.isActive ? (ar ? 'تعطيل' : 'Disable') : (ar ? 'تفعيل' : 'Enable') }}</button>
              </div>
            </article>
          } @empty { <p class="cs-empty">{{ ar ? 'لا توجد عناصر مطابقة.' : 'No matching entries.' }}</p> }
        </div>
      }
    </section>
  </div>
</main>`,
  styles: [`
    .cs-header { margin-block-end: 1rem; }
    .cs-subtitle { margin: .25rem 0 0; color: var(--muted); }
    .cs-tabs { display: flex; flex-wrap: wrap; gap: .5rem; margin-block: 1rem 1.25rem; }
    .cs-tabs button { display: inline-flex; align-items: center; gap: .45rem; background: var(--surface); color: var(--ink); border: 1px solid var(--line); border-radius: 999px; padding: .5rem 1rem; font-weight: 650; }
    .cs-tabs button[aria-pressed="true"] { background: var(--blue); color: #fff; border-color: var(--blue); }
    .cs-count { font-size: .75rem; padding: .1rem .45rem; border-radius: 999px; background: #00000014; }
    .cs-tabs button[aria-pressed="true"] .cs-count { background: #ffffff29; }
    .cs-banner { padding: .75rem 1rem; border-radius: 12px; background: #eaf5ef; color: #155c37; border: 1px solid #b8dec8; font-weight: 600; }
    .cs-banner.problem { background: #fdecec; color: #9a2520; border-color: #f3b8b5; }
    .cs-layout { display: grid; gap: 1.25rem; align-items: start; }
    .cs-form-card, .cs-list-card { background: var(--surface); border: 1px solid var(--line); border-radius: 18px; padding: clamp(1rem, 2.5vw, 1.5rem); box-shadow: var(--shadow-card); }
    .cs-card-head { display: flex; justify-content: space-between; align-items: center; gap: .75rem; margin-block-end: 1rem; }
    .cs-card-head h2 { margin: 0; font-size: 1.1rem; }
    .cs-form-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 13rem), 1fr)); gap: .9rem; }
    .cs-icon-dropdown { position: relative; border: 0 !important; padding: 0 !important; margin: 0 !important; background: transparent !important; }
    .cs-icon-trigger { display: flex; align-items: center; gap: .6rem; min-height: 44px; padding: 3px 10px 3px 4px; border: 1px solid #b9c9d5; border-radius: 10px; background: var(--surface); cursor: pointer; list-style: none; font-weight: 600; }
    .cs-map-trigger { display: flex; align-items: center; gap: .5rem; min-height: 44px; width: 100%; justify-content: flex-start; }
    .cs-map-trigger small { margin-inline-start: auto; color: var(--muted); font-size: .78rem; }
    .cs-modal-backdrop { position: fixed; inset: 0; z-index: 60; background: #0d213680; display: grid; place-items: center; padding: 1rem; }
    .cs-modal-card { width: min(100%, 40rem); background: var(--surface); border-radius: 18px; overflow: hidden; box-shadow: 0 18px 48px #0d213640; }
    .cs-map-head { display: flex; justify-content: space-between; align-items: center; gap: .5rem; padding: .75rem 1rem; font-size: .9rem; font-weight: 700; color: var(--navy); border-bottom: 1px solid var(--line); }
    .cs-city-map { width: 100%; height: 360px; z-index: 1; }
    .cs-icon-trigger::-webkit-details-marker { display: none; }
    .cs-icon-preview { display: grid; place-items: center; flex: 0 0 36px; height: 36px; border-radius: 8px; background: var(--surface-subtle); color: var(--blue); font-size: 1.15rem; }
    .cs-icon-menu { position: absolute; inset-inline: 0; inset-block-start: calc(100% + 4px); z-index: 20; max-height: 260px; overflow-y: auto; padding: 6px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); box-shadow: 0 12px 32px #112b4226; display: grid; gap: 2px; }
    .cs-icon-option { display: flex; align-items: center; gap: .65rem; width: 100%; min-height: 38px; padding: 6px 10px; border: 0; border-radius: 8px; background: transparent; color: var(--ink); font: inherit; font-size: .88rem; text-align: start; cursor: pointer; }
    .cs-icon-option:hover, .cs-icon-option.active { background: #edf4f8; color: var(--blue); font-weight: 700; }
    .cs-icon-option app-icon { font-size: 1.1rem; color: var(--blue); }
    .cs-toggles { display: flex; flex-wrap: wrap; gap: 1rem 1.5rem; margin-block: 1rem; padding: .75rem 1rem; border-radius: 12px; background: #f6f9fc; border: 1px solid var(--line); }
    .cs-switch { display: inline-flex !important; align-items: center; gap: .55rem; cursor: pointer; font-weight: 650; }
    .cs-switch input[type="checkbox"] { width: 18px; height: 18px; accent-color: var(--blue); cursor: pointer; }
    .cs-form-actions { margin-top: .5rem; }
    .cs-toolbar { display: grid; grid-template-columns: 1fr auto auto; gap: .65rem; margin-block-end: 1rem; }
    @media (max-width: 640px) { .cs-toolbar { grid-template-columns: 1fr; } }
    .cs-group-block + .cs-group-block { margin-block-start: 1.5rem; }
    .cs-group-title { display: flex; align-items: center; gap: .5rem; margin: 0 0 .75rem; font-size: 1rem; color: var(--navy); border-block-end: 1px solid var(--line); padding-block-end: .45rem; }
    .cs-group-title span { color: var(--muted); font-size: .85rem; font-weight: 500; }
    .cs-items-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 250px), 1fr)); gap: .75rem; }
    .cs-item-card { display: grid; gap: .65rem; padding: .9rem; border: 1px solid var(--line); border-radius: 14px; background: #fff; box-shadow: none !important; }
    .cs-item-card.cs-selected { border-color: var(--blue); background: #f0f8ff; }
    .cs-item-card.cs-inactive { opacity: .72; background: #f8fafc; }
    .cs-item-main { display: flex; align-items: center; gap: .7rem; }
    .cs-item-icon { display: grid; place-items: center; flex: 0 0 38px; height: 38px; border-radius: 10px; background: #eef5fa; color: var(--blue); }
    .cs-item-main strong { display: block; font-size: .95rem; }
    .cs-item-main small { color: var(--muted); font-size: .78rem; }
    .cs-item-meta { display: flex; flex-wrap: wrap; gap: .4rem; }
    .cs-badge { font-size: .74rem; padding: .2rem .55rem; border-radius: 999px; background: #eef2f6; color: var(--muted); font-weight: 650; }
    .cs-badge-active { background: #e6f4ec; color: #166534; }
    .cs-badge-popular { background: #fff4e5; color: #9a5400; }
    .cs-item-actions { display: flex; gap: .45rem; padding-top: .5rem; border-top: 1px solid var(--line); }
    .cs-small-btn { min-height: 36px !important; padding: .35rem .7rem !important; font-size: .82rem !important; }
    .cs-empty { color: var(--muted); text-align: center; padding: 1.5rem 0; }
  `],
})
export class CatalogSettings {
  readonly catalog = inject(CatalogOptions);
  readonly icons = iconNames;
  readonly rows = signal<CatalogOption[]>([]);
  readonly kind = signal('amenity');
  readonly editing = signal(false);
  readonly busy = signal(false);
  readonly saved = signal(false);
  readonly message = signal('');
  readonly isError = signal(false);
  readonly search = signal('');
  readonly groupFilter = signal('');
  readonly activeFilter = signal('');

  readonly kinds = [
    ['amenity', 'المرافق', 'Amenities'],
    ['group', 'تصنيفات المرافق', 'Groups'],
    ['city', 'المناطق والمدن', 'Cities'],
    ['property', 'أنواع الإقامات', 'Property types'],
    ['service', 'أنواع الخدمات', 'Service types'],
  ] as const;

  readonly groups = computed(() => this.rows().filter(x => x.kind === 'group'));
  private readonly cityMapEl = viewChild<ElementRef<HTMLElement>>('cityMap');
  private cityMap?: LeafletMap;
  private cityMarker?: LeafletMarker;
  readonly cityMapOpen = signal(false);
  cityLat: number | null = 30.0444;
  cityLng: number | null = 31.2357;

  draft: CatalogOption = this.blank('amenity');

  get ar() { return this.catalog.lang.language() === 'ar'; }

  readonly filteredRows = computed(() => {
    const q = this.search().trim().toLowerCase();
    const gf = this.groupFilter();
    const af = this.activeFilter();
    return this.rows().filter(row => {
      if (row.kind !== this.kind()) return false;
      if (gf && row.groupSlug !== gf) return false;
      if (af === 'active' && !row.isActive) return false;
      if (af === 'inactive' && row.isActive) return false;
      if (q && !(row.nameAr + ' ' + row.nameEn + ' ' + row.slug).toLowerCase().includes(q)) return false;
      return true;
    });
  });

  readonly groupedAmenities = computed(() => {
    const items = this.filteredRows();
    const groupList = this.groups();
    const result = groupList.map(g => ({
      ...g,
      items: items.filter(i => i.groupSlug === g.slug),
    })).filter(g => g.items.length > 0);
    const ungrouped = items.filter(i => !groupList.some(g => g.slug === i.groupSlug));
    if (ungrouped.length) {
      result.push({
        kind: 'group', slug: '_other', nameAr: 'أخرى', nameEn: 'Other',
        icon: 'home', groupSlug: null, sortOrder: 999, isActive: true, isPopular: false, items: ungrouped,
      });
    }
    return result;
  });

  constructor() { afterNextRender(() => this.load()); }

  countFor(k: string): number {
    return this.rows().filter(x => x.kind === k).length;
  }

  selectKind(k: string): void {
    this.kind.set(k);
    this.groupFilter.set('');
    this.start();
    this.closeCityMap();
  }

  openCityMap(): void {
    this.cityMapOpen.set(true);
    setTimeout(() => void this.initCityMap(), 50);
  }

  closeCityMap(): void {
    this.cityMapOpen.set(false);
    this.cityMap?.remove();
    this.cityMap = undefined;
    this.cityMarker = undefined;
  }

  private async initCityMap(): Promise<void> {
    const el = this.cityMapEl()?.nativeElement;
    if (!el) return;
    this.cityMap?.remove();
    const L = await loadLeaflet();
    const lat = this.cityLat ?? 30.0444;
    const lng = this.cityLng ?? 31.2357;
    const map = this.cityMap = L.map(el).setView([lat, lng], 8);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 18 }).addTo(map);
    const pinIcon = L.divIcon({
      className: 'cs-pin',
      html: '<span style="display:block;width:20px;height:20px;border-radius:50%;background:#144b7e;border:3px solid #fff;box-shadow:0 2px 8px #0006"></span>',
      iconSize: [20, 20],
      iconAnchor: [10, 10],
    });
    const marker = this.cityMarker = L.marker([lat, lng], { draggable: true, icon: pinIcon }).addTo(map);
    marker.on('dragend', () => {
      const pos = marker.getLatLng();
      this.cityLat = Number(pos.lat.toFixed(6));
      this.cityLng = Number(pos.lng.toFixed(6));
    });
    map.on('click', (e: { latlng: { lat: number; lng: number } }) => {
      this.cityLat = Number(e.latlng.lat.toFixed(6));
      this.cityLng = Number(e.latlng.lng.toFixed(6));
      marker.setLatLng([this.cityLat, this.cityLng]);
    });
  }

  blank(k = this.kind()): CatalogOption {
    const defaultGroup = k === 'amenity' ? (this.groups()[0]?.slug ?? null) : null;
    return { kind: k, slug: '', nameAr: '', nameEn: '', icon: 'home', groupSlug: defaultGroup, sortOrder: 0, isActive: true, isPopular: false };
  }

  start(): void {
    this.draft = this.blank();
    this.editing.set(false);
  }

  load(): void {
    this.catalog.http.get<CatalogOption[]>('/api/v1/catalog-options/manage').subscribe({
      next: r => {
        this.rows.set(r);
        if (!this.editing() && this.kind() === 'amenity' && !this.draft.groupSlug) {
          this.draft.groupSlug = r.find(x => x.kind === 'group')?.slug ?? null;
        }
      },
      error: () => { this.isError.set(true); this.message.set(this.ar ? 'تعذّر تحميل الكتالوج' : 'Could not load catalog'); },
    });
  }

  edit(row: CatalogOption): void {
    this.draft = { ...row };
    this.editing.set(true);
    this.message.set('');
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  toggleActive(row: CatalogOption): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.isError.set(false);
    const updated = { ...row, isActive: !row.isActive };
    this.catalog.http.put('/api/v1/catalog-options/' + row.kind + '/' + encodeURIComponent(row.slug), updated).subscribe({
      next: () => {
        this.busy.set(false);
        this.message.set(this.ar ? 'تم تحديث الحالة' : 'Status updated');
        this.load();
        this.catalog.reload();
      },
      error: () => {
        this.busy.set(false);
        this.isError.set(true);
        this.message.set(this.ar ? 'تعذّر تحديث الحالة' : 'Could not update status');
      },
    });
  }

  save(): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.isError.set(false);
    const params: Record<string, string> = {};
    if (this.kind() === 'city' && this.cityLat !== null && this.cityLng !== null) {
      params['lat'] = String(this.cityLat);
      params['lng'] = String(this.cityLng);
    }
    this.catalog.http.put('/api/v1/catalog-options/' + this.kind() + '/' + encodeURIComponent(this.draft.slug), this.draft, { params }).subscribe({
      next: () => {
        this.busy.set(false);
        this.saved.set(true);
        this.message.set('');
        setTimeout(() => this.saved.set(false), 2500);
        this.start();
        this.load();
        this.catalog.reload();
      },
      error: () => {
        this.busy.set(false);
        this.isError.set(true);
        this.message.set(this.ar ? 'راجع البيانات وحاول مجددًا' : 'Check the fields and try again');
      },
    });
  }
}
