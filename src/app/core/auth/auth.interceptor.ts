import { HttpErrorResponse, HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { catchError, from, switchMap, throwError } from 'rxjs';
import { AuthService } from './auth.service';

export const authInterceptor: HttpInterceptorFn = (request, next) => {
  const auth = inject(AuthService);
  const token = auth.accessToken();
  if (!token || !request.url.startsWith('/api/')) return next(request);
  const authenticated = (value: string) => request.clone({ setHeaders: { Authorization: `Bearer ${value}` } });
  return next(authenticated(token)).pipe(catchError((error: HttpErrorResponse) => {
    if (error.status !== 401 || request.url.startsWith('/api/v1/auth/')) return throwError(() => error);
    const latest = auth.accessToken();
    if (latest !== token) return latest ? next(authenticated(latest)) : throwError(() => error);
    return from(auth.refreshSession()).pipe(switchMap(success => {
      const updated = auth.accessToken();
      return success && updated ? next(authenticated(updated)) : throwError(() => error);
    }));
  }));
};
