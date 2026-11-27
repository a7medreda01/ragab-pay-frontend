import { CurrencyPipe } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { ChangeDetectionStrategy, Component, computed, DestroyRef, effect, inject, input, output, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { firstValueFrom } from 'rxjs';
import { CatalogOptions } from '../../catalog/catalog-options';
import { I18nService } from '../../core/i18n/i18n.service';
import { Icon } from '../../core/icons/icon';

export interface ServiceView {
  id: string;
  title: string;
  titleEn?: string;
  description: string;
  descriptionEn?: string;
  location: string;
  category: string;
  pricing: 'Person' | 'Group';
  unitPrice: number;
  durationMinutes: number;
  status: string;
  imageUrl: string;
  pickupLocation?: string | null;
  dropoffLocation?: string | null;
  features?: string[];
  galleryUrls?: string[];
  places?: string[];
  highlightsAr?: string[];
  highlightsEn?: string[];
  includesAr?: string[];
  includesEn?: string[];
}

interface SlotItem {
  id: string;
  startsAt: string;
  capacity: number;
  availableSeats: number;
  price: number;
  specialPrice?: number | null;
  place?: string | null;
}

interface TypeHint {
  route: boolean;
  defaultPricing: 'Person' | 'Group';
  durationAr: string;
  durationEn: string;
}

const TYPE_HINTS: Record<string, TypeHint> = {
  transfer: { route: true, defaultPricing: 'Group', durationAr: 'مدة الرحلة التقريبية (دقيقة)', durationEn: 'Estimated trip duration (min)' },
  tour: { route: false, defaultPricing: 'Person', durationAr: 'مدة الجولة (دقيقة)', durationEn: 'Tour duration (min)' },
  'sea-activity': { route: false, defaultPricing: 'Person', durationAr: 'مدة النشاط / التدريب (دقيقة)', durationEn: 'Activity / session duration (min)' },
  housekeeping: { route: false, defaultPricing: 'Group', durationAr: 'مدة الخدمة (دقيقة)', durationEn: 'Service duration (min)' },
  'car-rental': { route: false, defaultPricing: 'Group', durationAr: 'مدة الإيجار (دقيقة)', durationEn: 'Rental duration (min)' },
  qr: { route: false, defaultPricing: 'Person', durationAr: 'مدة الصلاحية بالدقائق (اختياري لـ QR)', durationEn: 'Validity in minutes (optional for QR)' },
};

const FALLBACK_HINT: TypeHint = {
  route: false,
  defaultPricing: 'Person',
  durationAr: 'المدة (دقيقة)',
  durationEn: 'Duration (min)',
};

@Component({
  selector: 'app-service-wizard',
  imports: [CurrencyPipe, Icon],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './service-wizard.html',
  styleUrl: './service-wizard.css',
})
export class ServiceWizard {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  protected readonly settings = inject(CatalogOptions);
  protected readonly i18n = inject(I18nService);

  readonly service = input<ServiceView | null>(null);
  readonly startStep = input(1);
  readonly closed = output<boolean>();

  protected readonly ar = computed(() => this.i18n.language() === 'ar');
  protected readonly steps = [
    { n: 1, ar: 'نوع الخدمة', en: 'Service type' },
    { n: 2, ar: 'الوصف والمميزات', en: 'Details' },
    { n: 3, ar: 'السعر والمدة', en: 'Pricing' },
    { n: 4, ar: 'الصور', en: 'Photos' },
    { n: 5, ar: 'المواعيد', en: 'Sessions' },
    { n: 6, ar: 'المراجعة والإرسال', en: 'Review' },
  ];

  protected readonly step = signal(1);
  protected readonly maxReached = signal(1);
  protected readonly draftId = signal<string | null>(null);
  protected readonly changed = signal(false);
  protected readonly busy = signal(false);
  protected readonly errorMsg = signal('');
  protected readonly savedBanner = signal('');

  protected readonly title = signal('');
  protected readonly titleEn = signal('');
  protected readonly category = signal('transfer');
  protected readonly location = signal('');
  protected readonly pickupLocation = signal('');
  protected readonly dropoffLocation = signal('');
  protected readonly places = signal<string[]>([]);
  protected readonly newPlace = signal('');
  protected readonly description = signal('');
  protected readonly descriptionEn = signal('');
  protected readonly highlightsText = signal('');
  protected readonly highlightsEnText = signal('');
  protected readonly includesText = signal('');
  protected readonly includesEnText = signal('');
  protected readonly features = signal<string[]>([]);
  protected readonly pricing = signal<'Person' | 'Group'>('Group');
  protected readonly unitPrice = signal<number>(0);
  protected readonly durationMinutes = signal<number>(60);
  protected readonly gallery = signal<string[]>([]);
  protected readonly coverUrl = signal('/assets/exp-cairo.svg');

  protected readonly uploadProgress = signal('');
  protected readonly slots = signal<SlotItem[]>([]);
  protected readonly editingSlotId = signal<string | null>(null);
  protected readonly slotDate = signal('');
  protected readonly slotTime = signal('10:00');
  protected readonly slotCapacity = signal(4);
  protected readonly slotPrice = signal<string>('');
  protected readonly slotPlace = signal<string>('');

  protected readonly isPublished = computed(() => this.service()?.status === 'Published');

  protected readonly serviceTypes = computed(() => this.settings.list('service'));
  protected readonly featureOptions = computed(() => this.settings.list('service-feature'));
  protected readonly typeHint = computed(() => TYPE_HINTS[this.category()] ?? FALLBACK_HINT);

  protected readonly checks = computed(() => {
    const descOk = this.description().trim().length >= 20;
    const locOk = true; // Location is optional
    const price = this.unitPrice();
    const priceOk = price >= 0.01 && price <= 1_000_000;
    const dur = this.durationMinutes();
    const isQr = this.category() === 'qr';
    const durOk = isQr ? (dur === 0 || (dur >= 15 && dur <= 1440)) : (dur >= 15 && dur <= 1440);
    const routeRequired = this.typeHint().route;
    const routeOk = !routeRequired || (this.pickupLocation().trim().length > 0 && this.dropoffLocation().trim().length > 0);
    const photosOk = this.gallery().length >= 3;
    const slotsOk = this.slots().length >= 1;
    return {
      titleOk: this.title().trim().length >= 5,
      descOk,
      locOk,
      priceOk,
      durOk,
      routeRequired,
      routeOk,
      photosOk,
      slotsOk,
      allPassed: this.title().trim().length >= 5 && descOk && priceOk && durOk && routeOk && photosOk && slotsOk,
    };
  });

  constructor() {
    effect(() => {
      const row = this.service();
      const targetStep = this.startStep();
      if (row) {
        this.draftId.set(row.id);
        this.title.set(row.title ?? '');
        this.titleEn.set(row.titleEn ?? '');
        this.category.set(row.category || 'transfer');
        this.location.set(row.location ?? '');
        this.pickupLocation.set(row.pickupLocation ?? '');
        this.dropoffLocation.set(row.dropoffLocation ?? '');
        this.places.set(row.places ?? []);
        this.description.set(row.description ?? '');
        this.descriptionEn.set(row.descriptionEn ?? '');
        this.highlightsText.set((row.highlightsAr ?? []).join('\n'));
        this.highlightsEnText.set((row.highlightsEn ?? []).join('\n'));
        this.includesText.set((row.includesAr ?? []).join('\n'));
        this.includesEnText.set((row.includesEn ?? []).join('\n'));
        this.features.set(row.features ?? []);
        this.pricing.set(row.pricing || 'Person');
        this.unitPrice.set(row.unitPrice ?? 0);
        this.durationMinutes.set(row.durationMinutes || 60);
        this.gallery.set(row.galleryUrls ?? []);
        this.coverUrl.set(row.imageUrl || '/assets/exp-cairo.svg');
        this.maxReached.set(6);
        this.step.set(targetStep);
        this.loadSlots(row.id);
      } else {
        const firstType = this.serviceTypes()[0]?.slug || 'transfer';
        const hint = TYPE_HINTS[firstType] ?? FALLBACK_HINT;
        this.draftId.set(null);
        this.category.set(firstType);
        this.pricing.set(hint.defaultPricing);
        this.step.set(1);
        this.maxReached.set(1);
      }
    }, { allowSignalWrites: true });
  }

  protected selectCategory(slug: string): void {
    this.category.set(slug);
    if (!this.draftId()) {
      const hint = TYPE_HINTS[slug] ?? FALLBACK_HINT;
      this.pricing.set(hint.defaultPricing);
    }
  }

  protected toggleFeature(slug: string): void {
    const cur = this.features();
    this.features.set(cur.includes(slug) ? cur.filter(x => x !== slug) : [...cur, slug]);
  }

  protected addPlace(): void {
    const val = this.newPlace().trim();
    if (!val || this.places().length >= 20) return;
    if (!this.places().includes(val)) this.places.set([...this.places(), val]);
    this.newPlace.set('');
  }

  protected updatePlace(idx: number, val: string): void {
    const next = [...this.places()];
    next[idx] = val;
    this.places.set(next);
  }

  protected removePlace(idx: number): void {
    this.places.set(this.places().filter((_, i) => i !== idx));
  }

  protected canVisit(n: number): boolean {
    if (n > this.maxReached()) return false;
    if (n >= 4 && !this.draftId()) return false;
    return true;
  }

  protected goStep(n: number): void {
    if (!this.canVisit(n) || this.busy()) return;
    this.errorMsg.set('');
    this.savedBanner.set('');
    this.step.set(n);
    if (n === 5 && this.draftId()) this.loadSlots(this.draftId()!);
  }

  protected prevStep(): void {
    if (this.step() > 1 && !this.busy()) {
      this.errorMsg.set('');
      this.savedBanner.set('');
      this.step.set(this.step() - 1);
    }
  }

  protected close(): void {
    if (!this.busy()) this.closed.emit(this.changed());
  }

  protected async saveDraftOnly(): Promise<void> {
    this.errorMsg.set('');
    this.savedBanner.set('');
    if (!this.validateTitle()) return;
    const saved = await this.persistDraft();
    if (saved) {
      this.savedBanner.set(this.ar() ? 'تم حفظ المسودة' : 'Draft saved');
    }
  }

  protected async saveAndContinue(): Promise<void> {
    this.errorMsg.set('');
    this.savedBanner.set('');
    const current = this.step();
    if (!this.validateStepClient(current)) return;
    if (current <= 3) {
      const ok = await this.persistDraft();
      if (!ok) return;
    }
    const next = Math.min(6, current + 1);
    if (next > this.maxReached()) this.maxReached.set(next);
    this.step.set(next);
    if (next === 5 && this.draftId()) this.loadSlots(this.draftId()!);
  }

  protected async onFilesSelected(event: Event): Promise<void> {
    const inputEl = event.target as HTMLInputElement;
    const files = Array.from(inputEl.files ?? []);
    inputEl.value = '';
    const id = this.draftId();
    if (!id || !files.length) return;

    const valid: File[] = [];
    for (const file of files) {
      if (file.size > 5 * 1024 * 1024) {
        this.errorMsg.set(this.ar() ? `الصورة "${file.name}" تتجاوز الحد الأقصى 5 ميجابايت.` : `File "${file.name}" exceeds 5 MB.`);
        return;
      }
      if (!['image/jpeg', 'image/png', 'image/webp'].includes(file.type)) {
        this.errorMsg.set(this.ar() ? 'يرجى رفع صور بصيغة JPEG أو PNG أو WebP فقط.' : 'Upload JPEG, PNG, or WebP images only.');
        return;
      }
      valid.push(file);
    }

    if (this.gallery().length + valid.length > 12) {
      this.errorMsg.set(this.ar() ? 'الحد الأقصى للصور هو 12 صورة.' : 'Maximum 12 photos allowed.');
      return;
    }

    this.errorMsg.set('');
    this.busy.set(true);
    try {
      for (let i = 0; i < valid.length; i++) {
        this.uploadProgress.set(this.ar() ? `جارٍ رفع ${i + 1} / ${valid.length}` : `Uploading ${i + 1} / ${valid.length}`);
        const form = new FormData();
        form.append('image', valid[i]);
        const updated = await firstValueFrom(this.http.post<ServiceView>(`/api/v1/host/experiences/${id}/photos`, form));
        this.syncView(updated);
        this.changed.set(true);
      }
    } catch (err) {
      this.errorMsg.set(this.extractError(err));
    } finally {
      this.uploadProgress.set('');
      this.busy.set(false);
    }
  }

  protected setCover(url: string): void {
    const id = this.draftId();
    if (!id || this.busy()) return;
    this.busy.set(true);
    this.errorMsg.set('');
    this.http.put<ServiceView>(`/api/v1/host/experiences/${id}/cover?url=${encodeURIComponent(url)}`, {})
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: view => { this.syncView(view); this.changed.set(true); this.busy.set(false); },
        error: err => { this.errorMsg.set(this.extractError(err)); this.busy.set(false); },
      });
  }

  protected removePhoto(url: string): void {
    const id = this.draftId();
    if (!id || this.busy()) return;
    this.busy.set(true);
    this.errorMsg.set('');
    this.http.delete<ServiceView>(`/api/v1/host/experiences/${id}/photos?url=${encodeURIComponent(url)}`)
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: view => { this.syncView(view); this.changed.set(true); this.busy.set(false); },
        error: err => { this.errorMsg.set(this.extractError(err)); this.busy.set(false); },
      });
  }

  protected startEditSlot(slot: SlotItem): void {
    const dt = new Date(slot.startsAt);
    const dateStr = new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit' }).format(dt);
    const timeStr = new Intl.DateTimeFormat('en-GB', { timeZone: 'Africa/Cairo', hour: '2-digit', minute: '2-digit', hour12: false }).format(dt);
    this.editingSlotId.set(slot.id);
    this.slotDate.set(dateStr);
    this.slotTime.set(timeStr);
    this.slotCapacity.set(slot.capacity);
    this.slotPrice.set(slot.specialPrice != null ? String(slot.specialPrice) : '');
    this.slotPlace.set(slot.place ?? '');
    this.errorMsg.set('');
  }

  protected cancelEditSlot(): void {
    this.editingSlotId.set(null);
    this.slotPrice.set('');
    this.slotPlace.set('');
  }

  protected addSlot(event: SubmitEvent): void {
    event.preventDefault();
    const id = this.draftId();
    if (!id || this.busy()) return;
    if (!this.slotDate() || !this.slotTime() || this.slotCapacity() < 1 || this.slotCapacity() > 150) {
      this.errorMsg.set(this.ar() ? 'أدخل التاريخ والوقت والسعة (1 إلى 150).' : 'Enter a valid date, time, and capacity (1-150).');
      return;
    }
    this.busy.set(true);
    this.errorMsg.set('');
    const timeVal = this.slotTime().length === 5 ? this.slotTime() + ':00' : this.slotTime();
    const body = {
      date: this.slotDate(),
      time: timeVal,
      capacity: Number(this.slotCapacity()),
      specialPrice: this.slotPrice().trim() ? Number(this.slotPrice()) : null,
      place: this.slotPlace().trim() || null,
    };
    const editId = this.editingSlotId();
    const req$ = editId
      ? this.http.put(`/api/v1/host/experiences/${id}/schedule/${editId}`, body)
      : this.http.post(`/api/v1/host/experiences/${id}/schedule`, body);
    req$.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => {
        this.changed.set(true);
        this.editingSlotId.set(null);
        this.slotPrice.set('');
        this.slotPlace.set('');
        this.loadSlots(id);
      },
      error: err => { this.errorMsg.set(this.extractError(err)); this.busy.set(false); },
    });
  }

  protected deleteSlot(slotId: string): void {
    const id = this.draftId();
    if (!id || this.busy()) return;
    this.busy.set(true);
    this.errorMsg.set('');
    this.http.delete(`/api/v1/host/experiences/${id}/schedule/${slotId}`)
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => {
          this.changed.set(true);
          if (this.editingSlotId() === slotId) this.cancelEditSlot();
          this.loadSlots(id);
        },
        error: err => { this.errorMsg.set(this.extractError(err)); this.busy.set(false); },
      });
  }

  protected async savePublishedAndClose(): Promise<void> {
    this.errorMsg.set('');
    const ok = await this.persistDraft();
    if (ok) this.closed.emit(true);
  }

  protected submitForReview(): void {
    const id = this.draftId();
    if (!id || this.busy() || !this.checks().allPassed) return;
    this.busy.set(true);
    this.errorMsg.set('');
    this.http.put<ServiceView>(`/api/v1/host/experiences/${id}/publication`, true)
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => { this.busy.set(false); this.closed.emit(true); },
        error: err => { this.errorMsg.set(this.extractError(err)); this.busy.set(false); },
      });
  }

  protected formatSlotTime(iso: string): string {
    try {
      return new Intl.DateTimeFormat(this.ar() ? 'ar-EG' : 'en-EG', {
        dateStyle: 'medium',
        timeStyle: 'short',
        timeZone: 'Africa/Cairo',
      }).format(new Date(iso));
    } catch {
      return iso;
    }
  }

  private validateTitle(): boolean {
    const t = this.title().trim();
    if (t.length < 5 || t.length > 120) {
      this.errorMsg.set(this.ar() ? 'اسم الخدمة يجب أن يكون بين 5 و 120 حرفاً.' : 'Service title must be between 5 and 120 characters.');
      return false;
    }
    return true;
  }

  private validateStepClient(step: number): boolean {
    if (step === 1) {
      if (!this.validateTitle()) return false;
      if (this.typeHint().route && (!this.pickupLocation().trim() || !this.dropoffLocation().trim())) {
        this.errorMsg.set(this.ar() ? 'يرجى إدخال نقطة الاستقبال ونقطة الوصول.' : 'Enter both pickup and dropoff locations.');
        return false;
      }
    } else if (step === 2) {
      if (this.description().trim().length < 20) {
        this.errorMsg.set(this.ar() ? 'الوصف يجب ألا يقل عن 20 حرفاً.' : 'Description must be at least 20 characters.');
        return false;
      }
    } else if (step === 3) {
      if (this.unitPrice() < 0.01 || this.unitPrice() > 1_000_000) {
        this.errorMsg.set(this.ar() ? 'أدخل سعراً صحيحاً بالجنيه المصري.' : 'Enter a valid price in EGP.');
        return false;
      }
      if (this.category() !== 'qr' && (this.durationMinutes() < 15 || this.durationMinutes() > 1440)) {
        this.errorMsg.set(this.ar() ? 'المدة يجب أن تكون بين 15 و 1440 دقيقة.' : 'Duration must be between 15 and 1440 minutes.');
        return false;
      }
    } else if (step === 4 && this.gallery().length < 3) {
      this.errorMsg.set(this.ar() ? 'ارفع 3 صور على الأقل للخدمة قبل المتابعة.' : 'Upload at least 3 photos before continuing.');
      return false;
    } else if (step === 5 && this.slots().length < 1) {
      this.errorMsg.set(this.ar() ? 'أضف موعداً واحداً متاحاً على الأقل قبل المتابعة.' : 'Add at least 1 session before continuing.');
      return false;
    }
    return true;
  }

  private async persistDraft(): Promise<boolean> {
    this.busy.set(true);
    const payload = {
      title: this.title().trim(),
      titleEn: this.titleEn().trim() || null,
      description: this.description().trim(),
      descriptionEn: this.descriptionEn().trim() || null,
      location: this.location().trim(),
      category: this.category(),
      pricing: this.pricing(),
      unitPrice: Number(this.unitPrice()) || 0,
      durationMinutes: this.category() === 'qr' && !this.durationMinutes() ? 0 : (Number(this.durationMinutes()) || 0),
      pickupLocation: this.pickupLocation().trim() || null,
      dropoffLocation: this.dropoffLocation().trim() || null,
      features: this.features(),
      places: this.places().map(p => p.trim()).filter(Boolean),
      highlights: this.highlightsText().split('\n').map(x => x.trim()).filter(Boolean),
      highlightsEn: this.highlightsEnText().split('\n').map(x => x.trim()).filter(Boolean),
      includes: this.includesText().split('\n').map(x => x.trim()).filter(Boolean),
      includesEn: this.includesEnText().split('\n').map(x => x.trim()).filter(Boolean),
    };
    try {
      const id = this.draftId();
      const res = id
        ? await firstValueFrom(this.http.put<ServiceView>(`/api/v1/host/experiences/${id}`, payload))
        : await firstValueFrom(this.http.post<ServiceView>('/api/v1/host/experiences', payload));
      this.syncView(res);
      this.changed.set(true);
      if (this.maxReached() < 4) this.maxReached.set(4);
      return true;
    } catch (err) {
      this.errorMsg.set(this.extractError(err));
      return false;
    } finally {
      this.busy.set(false);
    }
  }

  private loadSlots(id: string): void {
    this.busy.set(true);
    this.http.get<SlotItem[]>(`/api/v1/host/experiences/${id}/schedule`)
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: list => { this.slots.set(list); this.busy.set(false); },
        error: () => { this.busy.set(false); },
      });
  }

  private syncView(view: ServiceView): void {
    this.draftId.set(view.id);
    this.gallery.set(view.galleryUrls ?? []);
    this.coverUrl.set(view.imageUrl || '/assets/exp-cairo.svg');
  }

  private extractError(err: unknown): string {
    if (err instanceof HttpErrorResponse) {
      const body = err.error;
      if (body && typeof body === 'object') {
        if (typeof body.detail === 'string' && body.detail) return body.detail;
        if (typeof body.title === 'string' && body.title) return body.title;
      }
    }
    return this.ar() ? 'حدث خطأ أثناء تنفيذ العملية. حاول مرة أخرى.' : 'Something went wrong. Please try again.';
  }
}
