import { ChangeDetectionStrategy, Component, input } from '@angular/core';

@Component({
  selector: 'app-navigation-art',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `<img [src]="'assets/nav-icons/' + name() + '.png?v=3'" alt="" aria-hidden="true" width="44" height="44" decoding="async">`,
  styles: [':host{display:inline-flex;align-items:center;justify-content:center;flex:none;inline-size:var(--nav-art-size,44px);block-size:var(--nav-art-size,44px);pointer-events:none;user-select:none;-webkit-user-select:none}img{width:100%;height:100%;object-fit:contain;display:block;pointer-events:none;user-select:none;-webkit-user-select:none;-webkit-touch-callout:none;filter:drop-shadow(0 2px 4px rgba(16,42,67,.12))}'],
})
export class NavigationArt {
  readonly name = input.required<'explore' | 'stay' | 'corporate' | 'services' | 'map' | 'assistant'>();
}
