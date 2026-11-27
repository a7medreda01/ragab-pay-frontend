import { CatalogOptions } from '../catalog/catalog-options';
import { Skeleton } from '../shared/skeleton/skeleton';
import { CurrencyPipe, DecimalPipe, NgTemplateOutlet } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, computed, DestroyRef, effect, inject, Injector, input, output, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { switchMap } from 'rxjs';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { AuthService } from '../core/auth/auth.service';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { Icon } from '../core/icons/icon';
import { PreviewSheet } from '../shared/preview-sheet/preview-sheet';
import { PaymentIntentService } from '../payments/payment-gateway/payment-intent.service';
import { ServiceWizard } from './service-wizard/service-wizard';

interface Activity {
  id: string; title: string; titleEn: string; description: string; descriptionEn: string;
  location: string; locationEn: string; category: string; pricing: 'Person' | 'Group';
  unitPrice: number; durationMinutes: number; status: string; imageUrl: string; rating?: number | null; reviewCount?: number;
  highlightsAr: string[]; highlightsEn: string[]; includesAr: string[]; includesEn: string[];
  hostNameAr: string; hostNameEn: string; hostVerified?: boolean;
  pickupLocation?: string | null; dropoffLocation?: string | null; features?: string[];
  galleryUrls?: string[]; places?: string[];
}
interface Slot { id: string; startsAt: string; capacity: number; availableSeats: number; price: number; specialPrice?: number | null; place?: string | null; }
interface Estimate { activity: string; slot: string; attendees: number; subtotal: number; serviceFee: number; total: number; key: string; }

@Component({
  selector: 'app-experiences',
  imports: [CurrencyPipe, DecimalPipe, NgTemplateOutlet, RouterLink, TranslatePipe, Icon, Skeleton, PreviewSheet, ServiceWizard],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './experiences.html',
  styleUrls: ['../admin/operations.css', './experiences.css', './experience-detail.css', './experience-reservation.css', './experience-responsive.css'],
})
export class Experiences {
  protected readonly settings = inject(CatalogOptions);
  readonly embedded = input(false);
  readonly searchQuery = input('');
  readonly searchCategory = input('all');
  readonly categorySelected = output<string>();
  private readonly http = inject(HttpClient);
  private readonly injector = inject(Injector);
  private readonly destroy = inject(DestroyRef);
  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly paymentIntents = inject(PaymentIntentService);
  protected readonly i18n = inject(I18nService);
  protected readonly mode: 'public' | 'host' | 'admin' = inject(ActivatedRoute).snapshot.data['mode'] ?? 'public';
  protected readonly detailId = inject(ActivatedRoute).snapshot.paramMap.get('id');
  protected readonly selectedExperience = computed(() => this.rows().find(row => row.id === this.detailId));
  protected readonly preview = signal<Activity | null>(null);
  protected readonly previewPhotos = computed(() => {
    const row = this.preview();
    return row ? [...new Set([this.image(row), ...(row.galleryUrls ?? [])])] : [];
  });
  protected readonly headings = { public: 'experience.title', host: 'experience.host', admin: 'experience.admin' };
  private readonly base = '/api/v1/' + (this.mode === 'public' ? '' : this.mode + '/') + 'experiences';
  protected get categories() {return this.settings.list('service').map(x=>x.slug);}
  protected readonly rows = signal<Activity[]>([]);
  protected readonly selectedCategory = signal('all');
  protected readonly routeCity = signal('');
  protected readonly filterText = signal('');
  protected readonly minPrice = signal<number | null>(null);
  protected readonly maxPrice = signal<number | null>(null);
  protected readonly sortOrder = signal<'default' | 'price_asc' | 'price_desc'>('default');
  protected readonly displayedRows = computed(() => {
    const category = this.selectedCategory();
    const query = this.filterText().trim().toLocaleLowerCase();
    const min = this.minPrice();
    const max = this.maxPrice();
    const filtered = this.rows().filter(row => {
      if (category !== 'all' && row.category !== category) return false;
      if (min != null && min > 0 && row.unitPrice < min) return false;
      if (max != null && max > 0 && row.unitPrice > max) return false;
      if (!query) return true;
      return `${row.title} ${row.titleEn ?? ''} ${row.location} ${row.locationEn ?? ''} ${row.description} ${row.descriptionEn ?? ''}`.toLocaleLowerCase().includes(query);
    });
    const sort = this.sortOrder();
    if (sort === 'price_asc') return [...filtered].sort((a, b) => a.unitPrice - b.unitPrice);
    if (sort === 'price_desc') return [...filtered].sort((a, b) => b.unitPrice - a.unitPrice);
    return filtered;
  });
  protected readonly shelves = computed(() => {
    const groups = new Map<string, Activity[]>();
    for (const row of this.displayedRows()) {
      const group = groups.get(row.category);
      if (group) group.push(row);
      else groups.set(row.category, [row]);
    }
    return Array.from(groups, ([category, rows]) => ({ category, rows }));
  });
  protected readonly open = signal('');
  protected readonly slots = signal<Slot[]>([]);
  protected readonly estimate = signal<Estimate | null>(null);
  protected readonly bookingModalOpen = signal(false);
  protected readonly bookingSuccess = signal(false);
  protected readonly bookingRow = signal<Activity | null>(null);
  protected readonly busy = signal(true);
  protected readonly error = signal(false);
  protected readonly notice = signal('');
  protected readonly offset = signal(0);
  protected readonly more = signal(false);

  protected readonly wizardOpen = signal(false);
  protected readonly wizardService = signal<Activity | null>(null);
  protected readonly wizardStart = signal(1);
  protected readonly detailRow = signal<Activity | null>(null);
  protected readonly detailSlots = signal<Slot[]>([]);
  protected readonly detailPhoto = signal('');
  protected readonly scheduleModalId = signal('');
  protected readonly scheduleModalRow = computed(() => this.rows().find(r => r.id === this.scheduleModalId()) ?? null);

  protected readonly editingSlotId = signal<string | null>(null);
  protected readonly slotFormDate = signal('');
  protected readonly slotFormTime = signal('10:00');
  protected readonly slotFormCapacity = signal(4);
  protected readonly slotFormPrice = signal('');
  protected readonly slotFormPlace = signal('');
  protected readonly slotError = signal('');
  protected readonly quickPlaceInput = signal('');

  private readonly activatedRoute = inject(ActivatedRoute);

  constructor() {
    this.activatedRoute.queryParamMap.pipe(takeUntilDestroyed(this.destroy)).subscribe(params => {
      const cat = params.get('category');
      this.selectedCategory.set(cat || 'all');
      this.routeCity.set(params.get('city')?.trim() ?? '');
    });
    afterNextRender(() => {
      effect(() => {
        const city = (this.searchQuery() || this.routeCity()).trim();
        const cat = this.embedded() ? this.searchCategory() : this.selectedCategory();
        if (this.embedded()) {
          this.selectedCategory.set(cat || 'all');
        }
        this.list(0, city, cat);
      }, { injector: this.injector });
    });
  }

  protected categoryIconUrl(slug: string): string {
    const ic = this.settings.list('service').find(c => c.slug === slug)?.icon;
    if (ic && (ic.startsWith('data:image/') || ic.startsWith('http') || ic.startsWith('/'))) return ic;
    return `/assets/service-icons/${slug}.png`;
  }

  protected onCategoryTileClick(event: Event, category: string): void {
    if (!this.embedded()) return;
    event.preventDefault();
    this.selectCategoryFilter(category);
  }

  protected selectCategoryFilter(category: string): void {
    this.selectedCategory.set(category);
    if (this.embedded()) {
      this.categorySelected.emit(category);
      return;
    }
    void this.router.navigate([], {
      relativeTo: this.activatedRoute,
      queryParams: { category: category === 'all' ? null : category },
      queryParamsHandling: 'merge',
      replaceUrl: true,
    });
  }

  protected openWizard(row: Activity | null, start = 1): void {
    this.wizardService.set(row);
    this.wizardStart.set(start);
    this.wizardOpen.set(true);
  }

  protected closeWizard(changed: boolean): void {
    this.wizardOpen.set(false);
    this.wizardService.set(null);
    if (changed) this.list(0);
  }

  protected openDetails(row: Activity): void {
    this.detailRow.set(row);
    this.detailPhoto.set(this.image(row));
    this.detailSlots.set([]);
    this.http.get<Slot[]>(this.base + '/' + row.id + '/schedule').pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: list => this.detailSlots.set(list),
      error: () => this.detailSlots.set([]),
    });
  }

  protected closeDetails(): void {
    this.detailRow.set(null);
    this.detailSlots.set([]);
  }

  protected editFromDetails(row: Activity): void {
    this.closeDetails();
    this.openWizard(row, 1);
  }

  protected detailGallery(row: Activity): string[] {
    return [...new Set([this.image(row), ...(row.galleryUrls ?? [])])].filter(Boolean);
  }

  protected openScheduleModal(row: Activity): void {
    this.cancelEditHostSlot();
    this.scheduleModalId.set(row.id);
    this.reloadSchedule(row.id);
  }

  protected closeScheduleModal(): void {
    this.scheduleModalId.set('');
    this.open.set('');
    this.slots.set([]);
    this.cancelEditHostSlot();
  }

  protected editRouteFromSchedule(row: Activity): void {
    this.closeScheduleModal();
    this.openWizard(row, 1);
  }

  protected openPreview(event: MouseEvent, row: Activity): void {
    if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    (event.currentTarget as HTMLElement).focus({ preventScroll: true });
    this.preview.set(row);
    this.schedule(row.id);
  }

  protected closePreview(): void {
    this.preview.set(null);
    this.open.set('');
    this.slots.set([]);
    this.estimate.set(null);
    this.finish(true);
  }

  protected list(offset: number, city?: string, category?: string): void {
    this.begin();
    const params: Record<string, string | number> = { offset };
    const resolvedCity = (city ?? (this.searchQuery() || this.routeCity())).trim();
    const resolvedCat = category ?? (this.embedded() ? this.searchCategory() : this.selectedCategory());
    if (resolvedCity) params['city'] = resolvedCity;
    if (resolvedCat && resolvedCat !== 'all') params['category'] = resolvedCat;
    this.http.get<Activity[]>(this.base, { params }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: rows => {
        this.rows.update(current => offset === 0 ? rows.slice(0, 20) : [...current, ...rows.slice(0, 20)]);
        this.offset.set(offset);
        this.more.set(rows.length > 20);
        this.busy.set(false);
        if (this.detailId && this.mode === 'public' && rows.some(row => row.id === this.detailId)) {
          this.schedule(this.detailId);
        }
      },
      error: () => this.finish(false),
    });
  }

  protected publish(item: Activity, publish: boolean): void {
    this.begin();
    this.http.put<Activity>(this.base + '/' + item.id + '/publication', publish)
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => this.list(this.offset()), error: () => this.finish(false),
      });
  }

  protected schedule(id: string): void {
    this.cancelEditHostSlot();
    if (this.open() === id) { this.open.set(''); this.slots.set([]); this.estimate.set(null); return; }
    this.reloadSchedule(id);
  }

  protected reloadSchedule(id: string): void {
    this.begin();
    this.open.set(id);
    this.slots.set([]);
    this.estimate.set(null);
    this.http.get<Slot[]>(this.base + '/' + id + '/schedule').pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: slots => {
        if (this.open() !== id) return;
        this.slots.set(slots);
        this.finish(true);
      },
      error: () => { if (this.open() === id) this.finish(false); },
    });
  }

  protected startEditHostSlot(slot: Slot): void {
    const dt = new Date(slot.startsAt);
    const dateStr = new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit' }).format(dt);
    const timeStr = new Intl.DateTimeFormat('en-GB', { timeZone: 'Africa/Cairo', hour: '2-digit', minute: '2-digit', hour12: false }).format(dt);
    this.editingSlotId.set(slot.id);
    this.slotFormDate.set(dateStr);
    this.slotFormTime.set(timeStr);
    this.slotFormCapacity.set(slot.capacity);
    this.slotFormPrice.set(slot.specialPrice != null ? String(slot.specialPrice) : '');
    this.slotFormPlace.set(slot.place ?? '');
    this.slotError.set('');
  }

  protected cancelEditHostSlot(): void {
    this.editingSlotId.set(null);
    this.slotFormPrice.set('');
    this.slotFormPlace.set('');
    this.slotError.set('');
  }

  protected saveHostSlot(event: SubmitEvent, id: string): void {
    event.preventDefault();
    if (!this.slotFormDate() || !this.slotFormTime() || this.slotFormCapacity() < 1 || this.slotFormCapacity() > 150) {
      this.slotError.set(this.isEnglish() ? 'Supply a valid date, time, and capacity.' : 'أدخل التاريخ والوقت وعدد المقاعد بشكل صحيح.');
      return;
    }
    this.slotError.set('');
    this.begin();
    const timeVal = this.slotFormTime().length === 5 ? this.slotFormTime() + ':00' : this.slotFormTime();
    const body = {
      date: this.slotFormDate(),
      time: timeVal,
      capacity: Number(this.slotFormCapacity()),
      specialPrice: this.slotFormPrice().trim() ? Number(this.slotFormPrice()) : null,
      place: this.slotFormPlace().trim() || null,
    };
    const slotId = this.editingSlotId();
    const req$ = slotId
      ? this.http.put(this.base + '/' + id + '/schedule/' + slotId, body)
      : this.http.post(this.base + '/' + id + '/schedule', body);
    req$.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.cancelEditHostSlot(); this.reloadSchedule(id); },
      error: (err: HttpErrorResponse) => {
        this.busy.set(false);
        this.slotError.set(err.error?.detail || err.error?.title || (this.isEnglish() ? 'Could not save session.' : 'تعذر حفظ الموعد. تأكد أن الموعد بعد 15 دقيقة من الآن على الأقل.'));
      },
    });
  }

  protected deleteHostSlot(id: string, slotId: string): void {
    this.slotError.set('');
    this.begin();
    this.http.delete(this.base + '/' + id + '/schedule/' + slotId).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => {
        if (this.editingSlotId() === slotId) this.cancelEditHostSlot();
        this.reloadSchedule(id);
      },
      error: (err: HttpErrorResponse) => {
        this.busy.set(false);
        this.slotError.set(err.error?.detail || err.error?.title || (this.isEnglish() ? 'Cannot delete session.' : 'تعذر حذف الموعد لوجود حجوزات مرتبطة به.'));
      },
    });
  }

  protected addQuickPlace(row: Activity): void {
    const val = this.quickPlaceInput().trim();
    if (!val || this.busy()) return;
    const current = row.places ?? [];
    if (current.includes(val)) { this.quickPlaceInput.set(''); return; }
    this.saveRowPlaces(row, [...current, val]);
    this.quickPlaceInput.set('');
  }

  protected removeQuickPlace(row: Activity, idx: number): void {
    if (this.busy()) return;
    const next = (row.places ?? []).filter((_, i) => i !== idx);
    this.saveRowPlaces(row, next);
  }

  private saveRowPlaces(row: Activity, places: string[]): void {
    this.begin();
    this.http.put<Activity>(`/api/v1/host/experiences/${row.id}`, {
      title: row.title,
      description: row.description,
      location: row.location,
      category: row.category,
      pricing: row.pricing,
      unitPrice: row.unitPrice,
      durationMinutes: row.durationMinutes,
      pickupLocation: row.pickupLocation ?? null,
      dropoffLocation: row.dropoffLocation ?? null,
      features: row.features ?? [],
      places,
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: updated => {
        this.rows.update(list => list.map(item => item.id === updated.id ? updated : item));
        this.busy.set(false);
      },
      error: () => this.finish(false),
    });
  }

  protected quote(event: SubmitEvent, activity: string, slot: string): void {
    const fields = this.form(event);
    const attendees = Number(fields['attendees']);
    this.begin();
    this.estimate.set(null);
    this.http.get<Pick<Estimate, 'subtotal' | 'serviceFee' | 'total'>>(this.base + '/' + activity + '/quote', {
      params: { slot, attendees },
    }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: totals => {
        if (this.open() !== activity) return;
        this.estimate.set({ activity, slot, attendees, ...totals, key: crypto.randomUUID() });
        this.finish(true);
      },
      error: () => { if (this.open() === activity) this.finish(false); },
    });
  }

  protected openBookingModal(row: Activity): void {
    this.bookingRow.set(row);
    this.bookingSuccess.set(false);
    this.bookingModalOpen.set(true);
  }

  protected async reserve(estimate: Estimate): Promise<void> {
    if (!this.auth.user() && !await this.auth.ensureSession()) {
      await this.router.navigate(['/account/login'], { queryParams: { returnUrl: '/experiences/' + estimate.activity } });
      return;
    }
    const row = this.rows().find(r => r.id === estimate.activity) ?? this.preview();
    const slot = this.slots().find(s => s.id === estimate.slot);
    this.paymentIntents.set({
      kind: 'service',
      title: row ? this.title(row) : '',
      subtitle: slot ? `${this.time(slot.startsAt)} · ${estimate.attendees}` : `${estimate.attendees}`,
      returnUrl: '/experiences/' + estimate.activity,
      subtotal: estimate.subtotal,
      serviceFee: estimate.serviceFee,
      total: estimate.total,
      activityId: estimate.activity,
      slotId: estimate.slot,
      attendees: estimate.attendees,
      idempotencyKey: estimate.key,
    });
    this.preview.set(null);
    await this.router.navigateByUrl('/payment-gateway');
  }

  protected redeem(event: SubmitEvent): void {
    const { code } = this.form(event);
    this.begin();
    this.notice.set('');
    this.http.post(this.base + '/voucher', { code }).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.notice.set('access.checkedIn'); this.finish(true); }, error: () => this.finish(false),
    });
  }

  protected time(iso: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', timeStyle: 'short', dateStyle: 'medium',
    }).format(new Date(iso));
  }

  protected scrollShelf(event: Event, direction: -1 | 1): void {
    const track = (event.currentTarget as HTMLElement).closest('.experience-shelf')?.querySelector<HTMLElement>('.experience-shelf-track');
    if (!track) return;
    const rtl = getComputedStyle(track).direction === 'rtl';
    track.scrollBy({ left: direction * track.clientWidth * .82 * (rtl ? -1 : 1), behavior: 'smooth' });
  }

  protected onShelfScroll(event: Event): void {
    const rail = event.currentTarget as HTMLElement;
    const rect = rail.getBoundingClientRect();
    const firstCard = rail.firstElementChild as HTMLElement | null;
    if (!firstCard) return;
    const cardRect = firstCard.getBoundingClientRect();
    const atLeftEnd = getComputedStyle(rail).direction === 'rtl'
      ? cardRect.right <= rect.right + 96
      : cardRect.left <= rect.left + 96;
    if (atLeftEnd && this.more() && !this.busy()) this.list(this.offset() + 20);
  }

  protected isEnglish(): boolean { return this.i18n.language() === 'en'; }
  protected title(row: Activity): string { return this.isEnglish() ? row.titleEn || row.title : row.title; }
  protected description(row: Activity): string { return this.isEnglish() ? row.descriptionEn || row.description : row.description; }
  protected location(row: Activity): string {
    const raw = (this.isEnglish() ? row.locationEn || row.location : row.location)?.trim() ?? '';
    if (!raw) return '';
    const match = this.settings.list('city').find(c => c.slug === raw || c.nameAr === raw || c.nameEn === raw);
    return match ? this.settings.label(match) : raw;
  }
  protected hostName(row: Activity): string { return this.isEnglish() ? row.hostNameEn || row.hostNameAr : row.hostNameAr || row.hostNameEn; }
  protected highlights(row: Activity): string[] {
    const feats = (row.features ?? []).map(f => this.settings.name('service-feature', f)).filter(Boolean);
    const base = this.isEnglish() ? row.highlightsEn : row.highlightsAr;
    return [...new Set([...feats, ...base])];
  }
  protected includes(row: Activity): string[] {
    const base = this.isEnglish() ? row.includesEn : row.includesAr;
    const extra: string[] = [];
    if (row.pickupLocation && row.dropoffLocation) extra.push(`${row.pickupLocation} → ${row.dropoffLocation}`);
    for (const p of row.places ?? []) {
      if (p) extra.push(`📍 ${p}`);
    }
    if (row.durationMinutes) extra.push(this.isEnglish() ? `${row.durationMinutes} min duration` : `المدة ${row.durationMinutes} دقيقة`);
    return [...new Set([...extra, ...base])];
  }

  protected image(row: Activity): string {
    if (row.imageUrl?.startsWith('/assets/experience-photos/')) return row.imageUrl;
    const file = row.imageUrl?.split('/').pop() ?? '';
    const demoPhotos: Record<string, string> = {
      'exp-pyramids.svg': '/assets/experience-photos/giza-pyramids.jpg',
      'exp-desert.svg': '/assets/experience-photos/desert-safari.jpg',
      'exp-cairo.svg': '/assets/experience-photos/old-cairo.jpg',
      'exp-reef.svg': '/assets/experience-photos/red-sea-snorkeling.jpg',
      'exp-nile.svg': '/assets/experience-photos/cairo-nile.jpg',
      'exp-transfer.svg': '/assets/experience-photos/airport-transfer.jpg',
    };
    if (file === 'exp-boat.svg') return row.titleEn.toLowerCase().includes('sunset')
      ? '/assets/experience-photos/el-gouna-yacht.jpg' : '/assets/experience-photos/red-sea-snorkeling.jpg';
    return demoPhotos[file] ?? row.imageUrl ?? '/assets/exp-cairo.svg';
  }

  protected imageFailed(event: Event): void {
    const image = event.currentTarget as HTMLImageElement;
    image.onerror = null;
    image.src = '/assets/exp-cairo.svg';
  }

  private form(event: SubmitEvent) {
    event.preventDefault();
    return Object.fromEntries(new FormData(event.currentTarget as HTMLFormElement));
  }

  private begin(): void { this.busy.set(true); this.error.set(false); }
  private finish(ok: boolean): void { this.error.set(!ok); this.busy.set(false); }
}
