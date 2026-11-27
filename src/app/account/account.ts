import { Component, computed, inject, signal } from '@angular/core';
import { HttpErrorResponse } from '@angular/common/http';
import { getCountries, getCountryCallingCode, parsePhoneNumberFromString, type CountryCode } from 'libphonenumber-js/min';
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
  protected country: CountryCode = 'EG';
  protected readonly countries = computed(() => {
    const language = this.i18n.language();
    const displayNames = new Intl.DisplayNames([language], { type: 'region' });
    return getCountries().map(code => ({
      code,
      name: displayNames.of(code) ?? code,
      flag: String.fromCodePoint(...Array.from(code, letter => 0x1f1e6 + letter.charCodeAt(0) - 65)),
      dial: '+' + getCountryCallingCode(code)
    })).sort((a, b) => a.name.localeCompare(b.name, language));
  });
  protected accountType: 'customer' | 'owner' | null = null;

  constructor() { this.registering.set(this.route.snapshot.data['register'] === true); }

  toggleMode(): void { this.registering.update(value => !value); this.error.set(''); }
  async submit(): Promise<void> {
    if (this.busy()) return;
    let phone = '';
    if (this.registering()) {
      if (!this.accountType) return;
      const input = this.phone.trim().replace(/[٠-٩۰-۹]/g, digit => String(digit.charCodeAt(0) & 15))
        .replace(/^00/, '+');
      const parsed = parsePhoneNumberFromString(input, { defaultCountry: this.country, extract: false });
      if (!parsed?.isValid() || parsed.ext) {
        this.error.set(this.i18n.text('account.invalidPhone'));
        return;
      }
      phone = parsed.number;
      if (this.password.length < 12) {
        this.error.set(this.i18n.text('account.passwordMinimum'));
        return;
      }
    }
    this.busy.set(true); this.error.set('');
    try {
      const user = this.registering() && this.accountType
        ? await this.auth.register({ firstName: this.firstName, lastName: this.lastName, email: this.email,
            password: this.password, preferredLanguage: this.i18n.language(), phone, accountType: this.accountType })
        : await this.auth.login(this.email, this.password);
      const returnUrl = this.route.snapshot.queryParamMap.get('returnUrl');
      const owner = user.roles.includes('Host');
      const destination = owner && (this.registering() || returnUrl === '/trips')
        ? '/host'
        : returnUrl ?? (owner ? '/host' : '/');
      await this.router.navigateByUrl(destination.startsWith('/') && !destination.startsWith('//') ? destination : '/');
    } catch (error: unknown) {
      let message = 'account.failure';
      if (error instanceof HttpErrorResponse) {
        if (error.status === 409) message = 'account.duplicate';
        if (error.status === 401) message = 'account.credentials';
        if (error.status === 400 && this.registering()) {
          const fields = Object.keys(error.error?.errors ?? {}).map(field => field.toLowerCase());
          message = fields.includes('phone') ? 'account.invalidPhone' : 'account.invalidRegistration';
        }
      }
      this.error.set(this.i18n.text(message));
    } finally { this.busy.set(false); }
  }
}
