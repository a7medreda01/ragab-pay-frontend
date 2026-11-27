import { CatalogOptions } from '../catalog/catalog-options';
import { afterNextRender, Component, ElementRef, inject, Injector, input, output, signal, viewChild } from '@angular/core';
import { Icon } from '../core/icons/icon';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { TranslatePipe } from '../core/i18n/translate.pipe';

export interface ListingDraft {
  name: string;
  nameEn: string;
  descriptionEn: string;
  location: string;
  category: string;
  privacyType?: string; bedrooms?: number; beds?: number; bathrooms?: number;
  regionSlug?: string; locationEn?: string; address?: string; amenities?: string[];
  description: string;
  nightlyRate: number;
  weeklyRate?: number | null;
  monthlyRate?: number | null;
  yearlyRate?: number | null;
  defaultPricePeriod?: 'Night' | 'Week' | 'Month' | 'Year';
  guests: number;
}

@Component({
  selector: 'app-listing-wizard',
  imports: [Icon, ReactiveFormsModule, TranslatePipe],
  templateUrl: './listing-wizard.html',
  styleUrl: './listing-management.css',
})
export class ListingWizard {
  protected readonly settings = inject(CatalogOptions);
  readonly busy = input(false);
  readonly saved = output<ListingDraft>();
  readonly cancelled = output<void>();
  private readonly injector = inject(Injector);
  private readonly title = viewChild.required<ElementRef<HTMLHeadingElement>>('title');
  protected readonly step = signal(0);
  protected readonly fields = [
    { key: 'name', label: 'host.nameAr', type: 'text', min: 5, max: 160 },
    { key: 'nameEn', label: 'host.nameEn', type: 'text', min: 5, max: 160 },
    { key: 'location', label: 'host.location', type: 'text', min: 2, max: 100 },
    { key: 'category', label: 'host.category', type: 'select', min: 0, max: 0 },
    { key: 'description', label: 'host.descriptionAr', type: 'textarea', min: 20, max: 2000 },
    { key: 'descriptionEn', label: 'host.descriptionEn', type: 'textarea', min: 20, max: 2000 },
    { key: 'guests', label: 'host.guests', type: 'number', min: 1, max: 100 },
    { key: 'nightlyRate', label: 'host.rate', type: 'number', min: 1, max: 1_000_000 },
  ] as const;
  protected citySearch = '';
  protected privacy='entire';
  protected capacity = { bedrooms:1, beds:1, bathrooms:1 };
  protected readonly counts = ['bedrooms','beds','bathrooms'] as const;
  protected readonly capacityNames = {bedrooms:['غرف النوم','Bedrooms'], beds:['الأسرّة','Beds'], bathrooms:['الحمامات','Bathrooms']};
  protected readonly privacyOptions = [['entire','مسكن كامل','Entire home'],['private','غرفة خاصة','Private room'],['shared','غرفة مشتركة','Shared room']];
  protected address = '';
  protected citySlug = '';
  protected amenities = new Set<string>();
  protected readonly form = inject(FormBuilder).nonNullable.group({
    name: ['', [Validators.required, Validators.minLength(5), Validators.maxLength(160)]],
    nameEn: ['', [Validators.required, Validators.minLength(5), Validators.maxLength(160)]],
    descriptionEn: ['', [Validators.required, Validators.minLength(20), Validators.maxLength(2000)]],
    location: ['', [Validators.required, Validators.minLength(2), Validators.maxLength(100)]],
    category: ['', Validators.required],
    description: ['', [Validators.required, Validators.minLength(20), Validators.maxLength(2000)]],
    guests: [1, [Validators.required, Validators.min(1), Validators.max(100), Validators.pattern(/^\d+$/)]],
    nightlyRate: [0, [Validators.required, Validators.min(1), Validators.max(1_000_000), Validators.pattern(/^\d+$/)]],
  });

  protected move(step: number): void {
    this.step.set(step);
    afterNextRender(() => this.title().nativeElement.focus(), { injector: this.injector });
  }

  protected continue(): void {
    if (this.busy()) return;
    const field = this.fields[this.step()];
    if (field) {
      const control = this.form.controls[field.key];
      control.markAsTouched();
      if (control.valid) this.move(this.step() + 1);
      return;
    }
    if (this.form.valid) {
      const city=this.settings.list('city').find(c=>c.slug===this.citySlug);
      if(city) this.saved.emit({...this.form.getRawValue(),...this.capacity,privacyType:this.privacy,regionSlug:city.slug,locationEn:city.nameEn,address:this.address,amenities:[...this.amenities]});
    }
  }
}
