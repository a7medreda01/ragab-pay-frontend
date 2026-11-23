import { ChangeDetectionStrategy, Component, DestroyRef, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { forkJoin } from 'rxjs';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { MapRegion, PublicMapPoint, RegionMapApi } from '../../core/maps/region-map-api';

@Component({
  selector: 'app-map-point',
  imports: [TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './map-point.html',
  styleUrl: './map-point.css',
})
export class MapPoint {
  readonly listingId = input.required<string>();
  private readonly api = inject(RegionMapApi);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected readonly regions = signal<MapRegion[] | null>(null);
  protected readonly point = signal<PublicMapPoint | null>(null);
  protected readonly busy = signal(false);
  protected readonly status = signal('');

  protected open(event: Event): void {
    if (!(event.currentTarget as HTMLDetailsElement).open || this.regions() || this.busy()) return;
    this.busy.set(true);
    this.status.set('');
    forkJoin({ regions: this.api.regions(), point: this.api.point(this.listingId()) })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: ({ regions, point }) => { this.regions.set(regions); this.point.set(point); this.busy.set(false); },
        error: () => this.finish('map.error'),
      });
  }

  protected save(event: SubmitEvent): void {
    event.preventDefault();
    if (this.busy()) return;
    const fields = new FormData(event.currentTarget as HTMLFormElement);
    const point = {
      regionSlug: String(fields.get('region')), latitude: Number(fields.get('latitude')),
      longitude: Number(fields.get('longitude')),
    };
    this.busy.set(true);
    this.api.savePoint(this.listingId(), point).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.point.set(point); this.finish('map.saved'); },
      error: () => this.finish('map.error'),
    });
  }

  protected remove(): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.api.removePoint(this.listingId()).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => { this.point.set(null); this.finish('map.removed'); },
      error: () => this.finish('map.error'),
    });
  }

  private finish(status: string): void {
    this.busy.set(false);
    this.status.set(status);
  }
}
