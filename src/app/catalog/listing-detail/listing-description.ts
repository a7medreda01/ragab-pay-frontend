import { ChangeDetectionStrategy, Component, computed, input } from '@angular/core';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Listing } from '../listing';

const previewLength = 240;

@Component({
  selector: 'app-listing-description',
  imports: [RouterLink, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @if (!showAll()) { <h3>{{ 'detail.about' | translate }}</h3> }
    <p>{{ text().value }}</p>
    @if (text().truncated) {
      <a class="more-link" [routerLink]="['/stay', listing().id, 'about']"
        [attr.aria-label]="'detail.moreAbout' | translate">{{ 'detail.showMore' | translate }}</a>
    }
  `,
  styles: [':host{display:block;padding-block-start:12px}h3{margin:0;font-size:1rem}p{white-space:pre-wrap;overflow-wrap:anywhere;font-size:.9rem;line-height:1.7;margin:.55rem 0 0}'],
})
export class ListingDescription {
  readonly listing = input.required<Listing>();
  readonly showAll = input(false);
  protected readonly text = computed(() => {
    const description = this.listing().description.trim();
    if (this.showAll() || description.length <= previewLength) {
      return { value: description, truncated: false };
    }
    const prefix = description.slice(0, previewLength);
    const boundary = prefix.search(/\s+\S*$/u);
    const value = boundary > previewLength / 2 ? prefix.slice(0, boundary) : prefix;
    return { value: value.trimEnd() + '…', truncated: true };
  });
}
