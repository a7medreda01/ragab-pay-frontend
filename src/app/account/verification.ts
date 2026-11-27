import { Skeleton } from '../shared/skeleton/skeleton';
import { afterNextRender, Component, inject, signal } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Router, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { I18nService } from '../core/i18n/i18n.service';
import { AuthService } from '../core/auth/auth.service';

import { Icon } from '../core/icons/icon';

interface Verification { id: string; documentType: string; status: string; reviewNote?: string; }
@Component({ imports: [RouterLink, TranslatePipe, Skeleton, Icon], templateUrl: './verification.html', styleUrl: './verification.css' })
export class VerificationPage {
  private readonly http = inject(HttpClient);
  protected readonly i18n = inject(I18nService);
  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  protected readonly verification = signal<Verification | null>(null);
  protected readonly verificationLoading = signal(true);
  protected readonly message = signal('');
  protected readonly busy = signal(false);
  protected readonly isHost = signal(false);
  protected readonly hostError = signal('');
  protected readonly docType = signal('NationalId');
  protected front: File | null = null;
  protected back: File | null = null;
  protected identityApproved() { return this.verification()?.status === 'Approved'; }
  protected canManageFinance() { return this.auth.hasRole('Finance', 'Admin'); }
  protected canManageSupport() { return this.auth.hasRole('Support', 'Admin'); }

  constructor() { afterNextRender(() => { this.load(); this.refreshRoles(); }); }
  protected choose(event: Event, side: 'front' | 'back'): void {
    const file = (event.target as HTMLInputElement).files?.[0] ?? null;
    if (side === 'front') this.front = file; else this.back = file;
  }
  protected submit(event: SubmitEvent): void {
    event.preventDefault();
    if (!this.front) { this.message.set('kyc.error'); return; }
    const form = new FormData(); form.append('documentType', this.docType()); form.append('front', this.front);
    if (this.back) form.append('back', this.back);
    this.busy.set(true); this.message.set('');
    this.http.post<Verification>('/api/v1/kyc', form).subscribe({
      next: value => { this.verification.set(value); this.message.set('kyc.sent'); this.busy.set(false); },
      error: () => { this.message.set('kyc.error'); this.busy.set(false); },
    });
  }
  protected activateHost(): void {
    this.busy.set(true);
    this.hostError.set('');
    this.http.post('/api/v1/host/account/activate', {}).subscribe({
      next: async () => { await this.auth.refreshSession(); this.isHost.set(this.auth.hasRole('Host', 'Admin')); this.busy.set(false); },
      error: error => { this.hostError.set(error.status === 403 ? 'roles.hostRestore' : 'state.error'); this.busy.set(false); },
    });
  }
  protected async logout(): Promise<void> { await this.auth.logout(); await this.router.navigateByUrl('/account/login'); }
  private load(): void { this.http.get<Verification>('/api/v1/kyc/me').subscribe({ next: item => { this.verification.set(item); this.verificationLoading.set(false); }, error: () => { this.verification.set(null); this.verificationLoading.set(false); } }); }
  private refreshRoles(): void { this.http.get<{roles:string[]}>('/api/v1/auth/me').subscribe({ next: me => this.isHost.set(me.roles.includes('Host') || me.roles.includes('Admin')), error: () => undefined }); }
}
