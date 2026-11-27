import { HttpClient } from '@angular/common/http';
import { afterNextRender, Component, inject, signal } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { AuthService } from '../core/auth/auth.service';
import { I18nService } from '../core/i18n/i18n.service';
import { Icon } from '../core/icons/icon';

@Component({ imports: [RouterLink, TranslatePipe, Icon], templateUrl: './account-profile.html', styleUrl: './account-profile.css' })
export class AccountProfile {
  protected readonly auth = inject(AuthService);
  protected readonly i18n = inject(I18nService);
  private readonly router = inject(Router);
  private readonly http = inject(HttpClient);
  protected readonly phone = signal('');
  protected readonly busy = signal(false);
  protected readonly ready = signal(false);
  protected readonly failure = signal(false);
  protected readonly saved = signal(false);
  protected readonly photoBusy = signal(false);
  protected readonly photoFailure = signal(false);

  constructor() { afterNextRender(() => this.loadPhone()); }

  protected loadPhone(): void {
    this.failure.set(false);
    this.http.get<{ phone: string | null }>('/api/v1/account/phone').subscribe({
      next: row => { this.phone.set(row.phone ?? ''); this.ready.set(true); },
      error: () => this.failure.set(true),
    });
  }

  protected savePhone(event: SubmitEvent, phone: string): void {
    event.preventDefault();
    if (this.busy() || !this.ready()) return;
    this.busy.set(true);
    this.failure.set(false);
    this.saved.set(false);
    this.http.put<{ phone: string | null }>('/api/v1/account/phone', JSON.stringify(phone), {
      headers: { 'Content-Type': 'application/json' },
    }).subscribe({
      next: row => { this.phone.set(row.phone ?? ''); this.saved.set(true); this.busy.set(false); },
      error: () => { this.failure.set(true); this.busy.set(false); },
    });
  }

  protected uploadPhoto(file: File | undefined): void {
    if (!file || this.photoBusy()) return;
    this.photoBusy.set(true);
    this.photoFailure.set(false);
    const form = new FormData();
    form.set('image', file, file.name);
    this.http.post<{ profileImageUrl: string }>('/api/v1/account/phone/profile-image', form).subscribe({
      next: row => { this.auth.updateProfileImage(row.profileImageUrl); this.photoBusy.set(false); },
      error: () => { this.photoFailure.set(true); this.photoBusy.set(false); },
    });
  }

  async logout(): Promise<void> {
    await this.auth.logout();
    await this.router.navigateByUrl('/account/login');
  }
}
