import { Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { AuthService } from '../core/auth/auth.service';
import { I18nService } from '../core/i18n/i18n.service';

@Component({ imports: [FormsModule, RouterLink, TranslatePipe], templateUrl: './account.html', styleUrl: './account.css' })
export class AccountPage {
  protected readonly auth = inject(AuthService);
  protected readonly i18n = inject(I18nService);
  protected readonly router = inject(Router);
  protected readonly route = inject(ActivatedRoute);
  protected readonly registering = signal(false);
  protected readonly busy = signal(false);
  protected readonly error = signal('');
  protected email = '';
  protected password = '';
  protected firstName = '';
  protected lastName = '';
  protected phone = '';

  constructor() { this.registering.set(this.route.snapshot.data['register'] === true); }

  toggleMode(): void { this.registering.update(value => !value); this.error.set(''); }
  async submit(): Promise<void> {
    this.busy.set(true); this.error.set('');
    try {
      if (this.registering()) await this.auth.register({ firstName: this.firstName, lastName: this.lastName, email: this.email, password: this.password, preferredLanguage: this.i18n.language(), phone: this.phone.trim() || undefined });
      else await this.auth.login(this.email, this.password);
      const destination = this.route.snapshot.queryParamMap.get('returnUrl') ?? '/';
      await this.router.navigateByUrl(destination.startsWith('/') && !destination.startsWith('//') ? destination : '/');
    } catch (error: any) {
      this.error.set(error?.status === 409 ? this.i18n.text('account.duplicate') : error?.status === 401 ? this.i18n.text('account.credentials') : this.i18n.text('account.failure'));
    } finally { this.busy.set(false); }
  }
}
