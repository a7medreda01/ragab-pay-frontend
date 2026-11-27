import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { DestroyRef, inject, Injectable, signal } from '@angular/core';
import { firstValueFrom } from 'rxjs';

export interface AuthUser { userId: string; email: string; firstName: string; lastName: string; roles: string[]; accessToken: string; accessTokenExpiresAtUtc: string; profileImageUrl?: string | null; }
export interface RegisterInput { firstName: string; lastName: string; email: string; password: string; preferredLanguage: 'ar' | 'en'; phone: string; accountType: 'customer' | 'owner'; }

@Injectable({ providedIn: 'root' })
export class AuthService {
  private static readonly sessionHintKey = 'ragabpay.auth.session';
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly current = signal<AuthUser | null>(null);
  private refreshWork: Promise<boolean> | null = null;
  private loggingOut = false;
  private refreshTimer?: ReturnType<typeof setTimeout>;
  readonly user = this.current.asReadonly();
  readonly accessToken = signal<string | null>(null);

  login(email: string, password: string): Promise<AuthUser> {
    return this.changeSession(async () => {
      const user = await firstValueFrom(this.http.post<AuthUser>('/api/v1/auth/login', { email, password }, { withCredentials: true }));
      return this.accept(user);
    });
  }

  requestPasswordReset(email: string): Promise<void> { return firstValueFrom(this.http.post<void>('/api/v1/auth/password-reset', { email })); }

  resetPassword(token: string, password: string): Promise<void> { return firstValueFrom(this.http.post<void>('/api/v1/auth/password-reset/confirm', { token, password })); }

  register(input: RegisterInput): Promise<AuthUser> {
    return this.changeSession(async () => {
      const user = await firstValueFrom(this.http.post<AuthUser>('/api/v1/auth/register', input, { withCredentials: true }));
      return this.accept(user);
    });
  }

  private async changeSession<T>(operation: () => Promise<T>): Promise<T> {
    const locks = globalThis.navigator?.locks;
    return locks ? await locks.request(AuthService.sessionHintKey, operation) : operation();
  }

  ensureSession(): Promise<boolean> {
    const user = this.current();
    if (user && Date.parse(user.accessTokenExpiresAtUtc) > Date.now() + 30_000) return Promise.resolve(true);
    return this.refreshSession().then(refreshed => refreshed || this.hasUnexpiredToken());
  }

  startSessionMaintenance(): void {
    const resume = () => {
      if (document.visibilityState === 'visible' && (this.current() || this.hasSessionHint()))
        void this.ensureSession();
    };
    document.addEventListener('visibilitychange', resume);
    window.addEventListener('pageshow', resume);
    window.addEventListener('online', resume);
    this.destroy.onDestroy(() => {
      clearTimeout(this.refreshTimer);
      document.removeEventListener('visibilitychange', resume);
      window.removeEventListener('pageshow', resume);
      window.removeEventListener('online', resume);
    });
    resume();
  }

  private hasUnexpiredToken(): boolean {
    const expires = this.current()?.accessTokenExpiresAtUtc;
    return !!expires && Date.parse(expires) > Date.now();
  }

  private scheduleRefresh(delay: number): void {
    clearTimeout(this.refreshTimer);
    if (typeof window === 'undefined') return;
    this.refreshTimer = setTimeout(() => {
      if (document.visibilityState === 'visible') void this.refreshSession();
    }, delay);
  }

  refreshSession(): Promise<boolean> {
    if (this.loggingOut) return Promise.resolve(false);
    if (!this.refreshWork) {
      this.refreshWork = this.changeSession(async () => {
        const user = await firstValueFrom(this.http.post<AuthUser>('/api/v1/auth/refresh', {}, { withCredentials: true }));
        this.accept(user);
        return true;
      })
        .catch((error: unknown) => {
          if (error instanceof HttpErrorResponse && (error.status === 401 || error.status === 403)) this.clear();
          else if (this.current() || this.hasSessionHint()) this.scheduleRefresh(20_000);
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
      await this.changeSession(() => firstValueFrom(this.http.post('/api/v1/auth/logout', {}, { withCredentials: true })));
    } finally {
      this.clear();
      this.loggingOut = false;
    }
  }

  hasRole(...roles: string[]): boolean { return !!this.current()?.roles.some(role => roles.includes(role)); }
  updateProfileImage(profileImageUrl: string): void {
    const user = this.current();
    if (user) this.current.set({ ...user, profileImageUrl });
  }
  hasSessionHint(): boolean {
    try { return globalThis.localStorage?.getItem(AuthService.sessionHintKey) === '1' ||
      globalThis.sessionStorage?.getItem(AuthService.sessionHintKey) === '1'; }
    catch { return false; }
  }
  private accept(user: AuthUser): AuthUser {
    this.current.set(user); this.accessToken.set(user.accessToken);
    try { globalThis.localStorage?.setItem(AuthService.sessionHintKey, '1'); } catch { /* protected routes can still use the refresh cookie */ }
    try { globalThis.sessionStorage?.setItem(AuthService.sessionHintKey, '1'); } catch { /* storage may be disabled */ }
    const expires = Date.parse(user.accessTokenExpiresAtUtc);
    if (Number.isFinite(expires)) this.scheduleRefresh(Math.max(1000, expires - Date.now() - 30_000));
    return user;
  }
  private clear(): void {
    clearTimeout(this.refreshTimer);
    this.current.set(null); this.accessToken.set(null);
    try { globalThis.localStorage?.removeItem(AuthService.sessionHintKey); } catch { /* storage may be disabled */ }
    try { globalThis.sessionStorage?.removeItem(AuthService.sessionHintKey); } catch { /* storage may be disabled */ }
  }
}
