import { inject } from '@angular/core';
import { CanActivateFn, Router } from '@angular/router';
import { AuthService } from './auth.service';

export const authenticatedGuard: CanActivateFn = async (_route, state) => {
  const auth = inject(AuthService);
  const router = inject(Router);
  return await auth.ensureSession() ? true : router.createUrlTree(['/account/login'], { queryParams: { returnUrl: state.url } });
};

export const roleGuard: CanActivateFn = async (route, state) => {
  const auth = inject(AuthService);
  const router = inject(Router);
  if (!await auth.ensureSession()) return router.createUrlTree(['/account/login'], { queryParams: { returnUrl: state.url } });
  const required = route.data['role'] as string;
  return auth.hasRole(required, 'Admin') ? true : router.createUrlTree(['/']);
};
