import { HttpClient } from '@angular/common/http';
import { inject, Injectable, signal } from '@angular/core';
import { firstValueFrom } from 'rxjs';

export interface AuthUser { userId: string; email: string; firstName: string; lastName: string; roles: string[]; accessToken: string; accessTokenExpiresAtUtc: string; }
export interface RegisterInput { firstName: string; lastName: string; email: string; password: string; preferredLanguage: 'ar' | 'en'; }

@Injectable({ providedIn: 'root' })
export class AuthService {
  private static readonly sessionHintKey = 'ragabpay.auth.session';
  private readonly http = inject(HttpClient);
  private readonly current = signal<AuthUser | null>(null);
  private refreshWork: Promise<boolean> | null = null;
  private loggingOut = false;
  readonly user = this.current.asReadonly();
  readonly accessToken = signal<string | null>(null);

  login(email: string, password: string): Promise<AuthUser> {
    return firstValueFrom(this.http.post<AuthUser>('/api/v1/auth/login', { email, password }, { withCredentials: true }))
      .then(user => this.accept(user));
  }

  requestPasswordReset(email: string): Promise<void> { return firstValueFrom(this.http.post<void>('/api/v1/auth/password-reset', { email })); }

  resetPassword(token: string, password: string): Promise<void> { return firstValueFrom(this.http.post<void>('/api/v1/auth/password-reset/confirm', { token, password })); }

  register(input: RegisterInput): Promise<AuthUser> {
    return firstValueFrom(this.http.post<AuthUser>('/api/v1/auth/register', input, { withCredentials: true }))
      .then(user => this.accept(user));
  }

  ensureSession(): Promise<boolean> {
    if (this.current()) return Promise.resolve(true);
    return this.refreshSession();
  }

  refreshSession(): Promise<boolean> {
    if (this.loggingOut) return Promise.resolve(false);
    if (!this.refreshWork) this.refreshWork = firstValueFrom(this.http.post<AuthUser>('/api/v1/auth/refresh', {}, { withCredentials: true }))
      .then(user => { this.accept(user); return true; }).catch(() => { this.clear(); return false; })
      .finally(() => { this.refreshWork = null; });
    return this.refreshWork;
  }

  async logout(): Promise<void> {
    if (this.loggingOut) return;
    this.loggingOut = true;
    try {
      await this.refreshWork;
      await firstValueFrom(this.http.post('/api/v1/auth/logout', {}, { withCredentials: true }));
    } finally {
      this.clear();
      this.loggingOut = false;
    }
  }

  hasRole(...roles: string[]): boolean { return !!this.current()?.roles.some(role => roles.includes(role)); }
  hasSessionHint(): boolean {
    try { return globalThis.sessionStorage?.getItem(AuthService.sessionHintKey) === '1'; }
    catch { return false; }
  }
  private accept(user: AuthUser): AuthUser {
    this.current.set(user); this.accessToken.set(user.accessToken);
    try { globalThis.sessionStorage?.setItem(AuthService.sessionHintKey, '1'); } catch { /* session restore remains available through protected routes */ }
    return user;
  }
  private clear(): void {
    this.current.set(null); this.accessToken.set(null);
    try { globalThis.sessionStorage?.removeItem(AuthService.sessionHintKey); } catch { /* ignore blocked storage */ }
  }
}
