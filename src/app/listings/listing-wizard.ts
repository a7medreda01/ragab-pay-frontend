import { afterNextRender, Component, ElementRef, inject, Injector, input, output, signal, viewChild } from '@angular/core';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { TranslatePipe } from '../core/i18n/translate.pipe';

export interface ListingDraft {
  name: string;
  location: string;
  category: string;
  description: string;
  nightlyRate: number;
  guests: number;
}

@Component({
  selector: 'app-listing-wizard',
  imports: [ReactiveFormsModule, TranslatePipe],
  templateUrl: './listing-wizard.html',
  styleUrl: './listing-management.css',
})
export class ListingWizard {
  readonly busy = input(false);
  readonly saved = output<ListingDraft>();
  readonly cancelled = output<void>();
  private readonly injector = inject(Injector);
  private readonly title = viewChild.required<ElementRef<HTMLHeadingElement>>('title');
  protected readonly step = signal(0);
  protected readonly fields = [
    { key: 'name', label: 'host.name', type: 'text', min: 5, max: 160 },
    { key: 'location', label: 'host.location', type: 'text', min: 2, max: 100 },
    { key: 'category', label: 'host.category', type: 'select', min: 0, max: 0 },
    { key: 'description', label: 'host.description', type: 'textarea', min: 20, max: 2000 },
    { key: 'guests', label: 'host.guests', type: 'number', min: 1, max: 100 },
    { key: 'nightlyRate', label: 'host.rate', type: 'number', min: 1, max: 1_000_000 },
  ] as const;
  protected readonly categories = ['apartment', 'chalet', 'villa', 'corporate'];
  protected readonly form = inject(FormBuilder).nonNullable.group({
    name: ['', [Validators.required, Validators.minLength(5), Validators.maxLength(160)]],
    location: ['', [Validators.required, Validators.minLength(2), Validators.maxLength(100)]],
    category: ['apartment', Validators.required],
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
    if (this.form.valid) this.saved.emit(this.form.getRawValue());
  }
}
