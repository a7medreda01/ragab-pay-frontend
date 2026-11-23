import { ChangeDetectionStrategy, Component } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Icon } from '../core/icons/icon';
import { TranslatePipe } from '../core/i18n/translate.pipe';

@Component({
  imports: [Icon, RouterLink, TranslatePipe],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <main>
      <app-icon name="assistant" />
      <h1>{{ 'nav.assistant' | translate }}</h1>
      <p class="status">{{ 'assistant.status' | translate }}</p>
      <p>{{ 'assistant.description' | translate }}</p>
      <a class="more-link" routerLink="/">{{ 'nav.discover' | translate }}</a>
    </main>
  `,
  styles: [`
    main { width: min(100% - 36px, 480px); margin: auto; padding: clamp(38px, 7vw, 90px) 0 56px; text-align: center; }
    app-icon { color: var(--blue); font-size: 2.2rem; padding: 12px; border-radius: 18px; background: var(--surface-subtle); }
    h1 { font-size: clamp(1.5rem, 4vw, 2.1rem); margin-block: 14px 8px; }
    p { color: var(--muted); line-height: 1.8; }
    .status { margin-block: 0; font-weight: 700; color: var(--blue); }
  `],
})
export class AssistantPage {}
