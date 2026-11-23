import { ChangeDetectionStrategy, Component, input } from '@angular/core';

@Component({
  selector: 'app-navigation-art',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <svg viewBox="0 0 40 40" aria-hidden="true" fill="none" stroke-linecap="round" stroke-linejoin="round">
      <ellipse cx="20" cy="34.5" rx="14" ry="2.5" fill="#163d58" opacity=".12"/>
      @switch (name()) {
        @case ('explore') {
          <circle cx="20" cy="18" r="14" fill="#12496d"/>
          <circle cx="20" cy="17" r="11.5" fill="#d8f0f2" stroke="#88bacc" stroke-width="1.5"/>
          <path d="M27 10l-4 10-10 4 4-10Z" fill="#efaf64" stroke="#194767" stroke-width="1.4"/>
          <path d="m17 14 6 6-10 4Z" fill="#2e7399"/>
          <circle cx="20" cy="17" r="1.5" fill="#fff"/>
        }
        @case ('stay') {
          <path d="M8 17 20 8l12 9v16H8Z" fill="#f4d5ad" stroke="#244b63" stroke-width="1.5"/>
          <path d="M20 8l12 9v16h-7V15Z" fill="#dab991"/>
          <path d="M5 18 19 6a1.6 1.6 0 0 1 2 0l14 12" stroke="#286a8b" stroke-width="4"/>
          <path d="M18 33V22h6v11" fill="#b76051" stroke="#864b46" stroke-width="1.4"/>
          <rect x="11" y="21" width="4.5" height="5" rx="1" fill="#a4dee6" stroke="#426f8a"/>
          <path d="M29 29h7l-1 5h-5Z" fill="#ba6d55"/><path d="M33 29c-4-3-4-7-3-8 2 0 3 2 3 4 1-3 3-4 4-4 0 4-2 7-4 8Z" fill="#549984"/>
        }
        @case ('corporate') {
          <path d="M8 15h12v19H8Z" fill="#78aabd" stroke="#285673" stroke-width="1.5"/>
          <path d="M18 8h13v26H18Z" fill="#c7e2e8" stroke="#285673" stroke-width="1.5"/>
          <path d="M27 9h3v24h-3Z" fill="#87b4c5"/>
          <path d="M22 13h2m-2 5h2m-2 5h2m-2 5h2M12 20h2m-2 5h2m-2 5h2" stroke="#356783" stroke-width="2"/>
          <path d="M6 34h28M21 5h6" stroke="#285673" stroke-width="2"/>
        }
        @case ('services') {
          <path d="M16 12V8h8v4" stroke="#284d67" stroke-width="2"/>
          <rect x="8" y="12" width="24" height="21" rx="4" fill="#c27351" stroke="#754e47" stroke-width="1.5"/>
          <path d="M12 13h5v19h-5Zm11 0h5v19h-5Z" fill="#f2bb79"/>
          <path d="M10 16h20" stroke="#f9dba8" opacity=".75"/>
          <path d="m22 22 6-3 2 5-6 3Z" fill="#e9f2ec" stroke="#618c83"/>
        }
        @case ('map') {
          <path d="m5 16 10-4 10 4 10-4v18l-10 4-10-4-10 4Z" fill="#dcebc9" stroke="#477972" stroke-width="1.4"/>
          <path d="M15 12v18l10 4V16Z" fill="#a9cfc2"/>
          <path d="m8 27 7-4 10 4 7-4" stroke="#fff" stroke-width="2"/>
          <path d="M26 13c0 5-6 9-6 9s-6-4-6-9a6 6 0 1 1 12 0Z" fill="#c77264" stroke="#8e4948" stroke-width="1.3"/>
          <circle cx="20" cy="13" r="2" fill="#fff3e2"/>
        }
        @case ('assistant') {
          <path d="m20 5 4.1 10.9L35 20l-10.9 4.1L20 35l-4.1-10.9L5 20l10.9-4.1Z" fill="#3c86a4" stroke="#245676" stroke-width="1.5"/>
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
}
