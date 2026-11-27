import { ChangeDetectionStrategy, Component, input } from '@angular/core';

@Component({
  selector: 'app-navigation-art',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <svg viewBox="0 0 40 40" aria-hidden="true" fill="none" stroke-linecap="round" stroke-linejoin="round">
      <defs>
        <linearGradient [attr.id]="'art-plate-' + name()" x2="34" y2="38" gradientUnits="userSpaceOnUse">
          <stop stop-color="#fff"/>
          <stop offset=".48" stop-color="#eef7ff"/>
          <stop offset="1" stop-color="#c5dced"/>
        </linearGradient>
        <linearGradient [attr.id]="'art-blue-' + name()" x2="30" y2="33" gradientUnits="userSpaceOnUse">
          <stop stop-color="#a8daed"/>
          <stop offset=".47" stop-color="#4e96bb"/>
          <stop offset="1" stop-color="#205780"/>
        </linearGradient>
        <linearGradient [attr.id]="'art-warm-' + name()" x2="27" y2="32" gradientUnits="userSpaceOnUse">
          <stop stop-color="#fff0d8"/>
          <stop offset=".46" stop-color="#dfb389"/>
          <stop offset="1" stop-color="#b16b53"/>
        </linearGradient>
      </defs>
      <rect x="1.5" y="2" width="37" height="36" rx="11" [attr.fill]="paint('plate')" stroke="#a9c5db" stroke-opacity=".65"/>
      <path d="M9 5h22" stroke="#fff" stroke-width="1.2" opacity=".85"/>
      <ellipse cx="20" cy="33.5" rx="11" ry="1.75" fill="#234e6a" opacity=".16"/>
      @switch (name()) {
        @case ('explore') {
          <path d="M9 17 20 8l11 9v14a2 2 0 0 1-2 2H11a2 2 0 0 1-2-2Z" [attr.fill]="paint('warm')" stroke="#285673" stroke-width="1.5"/>
          <path d="M6 18 20 6l14 12" [attr.stroke]="paint('blue')" stroke-width="4"/>
          <path d="M18 32v-8a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v8" fill="#356f94" stroke="#285673"/>
          <rect x="12" y="19" width="5" height="5" rx="1" fill="#d5f4ff" stroke="#356f94"/>
          <path d="M27 30h7m-2-3 2 3-2 3" stroke="#549984" stroke-width="1.7"/>
        }
        @case ('stay') {
          <path d="M8 17 20 8l12 9v16H8Z" [attr.fill]="paint('warm')" stroke="#244b63" stroke-width="1.5"/>
          <path d="M20 8l12 9v16h-7V15Z" fill="#dab991"/>
          <path d="M5 18 19 6a1.6 1.6 0 0 1 2 0l14 12" stroke="#286a8b" stroke-width="4"/>
          <path d="M18 33V22h6v11" fill="#b76051" stroke="#864b46" stroke-width="1.4"/>
          <rect x="11" y="21" width="4.5" height="5" rx="1" fill="#a4dee6" stroke="#426f8a"/>
          <path d="M29 29h7l-1 5h-5Z" fill="#ba6d55"/><path d="M33 29c-4-3-4-7-3-8 2 0 3 2 3 4 1-3 3-4 4-4 0 4-2 7-4 8Z" fill="#549984"/>
        }
        @case ('corporate') {
          <path d="M8 15h12v19H8Z" [attr.fill]="paint('blue')" stroke="#285673" stroke-width="1.5"/>
          <path d="M18 8h13v26H18Z" fill="#c7e2e8" stroke="#285673" stroke-width="1.5"/>
          <path d="M27 9h3v24h-3Z" fill="#87b4c5"/>
          <path d="M22 13h2m-2 5h2m-2 5h2m-2 5h2M12 20h2m-2 5h2m-2 5h2" stroke="#356783" stroke-width="2"/>
          <path d="M6 34h28M21 5h6" stroke="#285673" stroke-width="2"/>
        }
        @case ('services') {
          <path d="m9 20 4-8a4 4 0 0 1 3-2h8a4 4 0 0 1 3 2l4 8Z" fill="#bfe7f5" stroke="#285673" stroke-width="1.6"/>
          <path d="M15 13h10" stroke="#fff" stroke-width="1.4"/>
          <rect x="8" y="25" width="5" height="8" rx="2" fill="#26475f"/>
          <rect x="27" y="25" width="5" height="8" rx="2" fill="#26475f"/>
          <rect x="6" y="18" width="28" height="12" rx="4" [attr.fill]="paint('blue')" stroke="#285673" stroke-width="1.5"/>
          <path d="M9 23h4m14 0h4" stroke="#ffe3a7" stroke-width="2.4"/>
          <path d="M17 26h6" stroke="#214e70" stroke-width="1.5"/>
        }
        @case ('map') {
          <path d="m5 16 10-4 10 4 10-4v18l-10 4-10-4-10 4Z" fill="#dcebc9" stroke="#477972" stroke-width="1.4"/>
          <path d="M15 12v18l10 4V16Z" fill="#a9cfc2"/>
          <path d="m8 27 7-4 10 4 7-4" stroke="#fff" stroke-width="2"/>
          <path d="M26 13c0 5-6 9-6 9s-6-4-6-9a6 6 0 1 1 12 0Z" [attr.fill]="paint('blue')" stroke="#2e5c7a" stroke-width="1.3"/>
          <circle cx="20" cy="13" r="2" fill="#fff3e2"/>
        }
        @case ('assistant') {
          <path d="m20 5 4.1 10.9L35 20l-10.9 4.1L20 35l-4.1-10.9L5 20l10.9-4.1Z" [attr.fill]="paint('blue')" stroke="#245676" stroke-width="1.5"/>
          <path d="M20 7v13L7 20l9-4Z" fill="#bdebf0"/>
          <path d="M20 20h13l-9 4-4 9Z" fill="#8acdd6"/>
          <path d="m30 5 1.1 2.9L34 9l-2.9 1.1L30 13l-1.1-2.9L26 9l2.9-1.1Z" fill="#e6a65f"/>
        }
      }
    </svg>
  `,
  styles: [':host{display:inline-flex;flex:none;inline-size:var(--nav-art-size,38px);block-size:var(--nav-art-size,38px)}svg{width:100%;height:100%}'],
})
export class NavigationArt {
  readonly name = input.required<'explore' | 'stay' | 'corporate' | 'services' | 'map' | 'assistant'>();

  protected paint(tone: 'plate' | 'blue' | 'warm'): string {
    return `url(#art-${tone}-${this.name()})`;
  }
}
