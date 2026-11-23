import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { inject, Injectable, signal } from '@angular/core';
import { firstValueFrom } from 'rxjs';

export interface AuthUser { userId: string; email: string; firstName: string; lastName: string; roles: string[]; accessToken: string; accessTokenExpiresAtUtc: string; }
export interface RegisterInput { firstName: string; lastName: string; email: string; password: string; preferredLanguage: 'ar' | 'en'; phone?: string; }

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
    const user = this.current();
    if (user && Date.parse(user.accessTokenExpiresAtUtc) > Date.now() + 30_000) return Promise.resolve(true);
    return this.refreshSession();
  }

  refreshSession(): Promise<boolean> {
    if (this.loggingOut) return Promise.resolve(false);
    if (!this.refreshWork) {
      const refresh = () => firstValueFrom(this.http.post<AuthUser>('/api/v1/auth/refresh', {}, { withCredentials: true }));
      const locks = globalThis.navigator?.locks;
      this.refreshWork = Promise.resolve(locks ? locks.request(AuthService.sessionHintKey, refresh) : refresh())
        .then(user => { this.accept(user); return true; })
        .catch((error: unknown) => {
          if (error instanceof HttpErrorResponse && (error.status === 401 || error.status === 403)) this.clear();
          return false;
        })
        .finally(() => { this.refreshWork = null; });
    }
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
    try { return globalThis.localStorage?.getItem(AuthService.sessionHintKey) === '1' ||
      globalThis.sessionStorage?.getItem(AuthService.sessionHintKey) === '1'; }
    catch { return false; }
  }
  private accept(user: AuthUser): AuthUser {
    this.current.set(user); this.accessToken.set(user.accessToken);
    try { globalThis.localStorage?.setItem(AuthService.sessionHintKey, '1'); } catch { /* protected routes can still use the refresh cookie */ }
    return user;
  }
  private clear(): void {
    this.current.set(null); this.accessToken.set(null);
    try {
      globalThis.localStorage?.removeItem(AuthService.sessionHintKey);
      globalThis.sessionStorage?.removeItem(AuthService.sessionHintKey);
    } catch { /* ignore blocked storage */ }
  }
}
