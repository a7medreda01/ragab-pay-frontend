import { Routes } from '@angular/router';
import { authenticatedGuard, roleGuard } from './core/auth/auth.guards';

const loadListingManagement = () => import('./listings/listing-management').then(module => module.ListingManagement);
const loadListingSection = () => import('./catalog/listing-detail/listing-section').then(module => module.ListingSection);

export const routes: Routes = [
  { path: 'host', canActivate: [roleGuard], data: { role: 'Host' }, loadComponent: loadListingManagement },
  { path: 'host/check-in', canActivate: [roleGuard], data: { role: 'Host' }, loadComponent: () => import('./host/access-scanner/access-scanner').then(module => module.AccessScanner) },
  { path: 'host/earnings', canActivate: [roleGuard], data: { role: 'Host' }, loadComponent: () => import('./host/earnings/earnings').then(module => module.Earnings) },
  { path: 'host/bookings', canActivate: [roleGuard], data: { role: 'Host' }, loadComponent: () => import('./host/bookings/bookings').then(module => module.HostBookings) },
  { path: 'host/experiences', canActivate: [roleGuard], data: { role: 'Host', mode: 'host' }, loadComponent: () => import('./experiences/experiences').then(module => module.Experiences) },
  { path: 'admin/experiences/:id', canActivate: [roleGuard], data: { role: 'Admin', experience: true }, loadComponent: () => import('./admin/catalog-admin').then(m => m.CatalogAdmin) },
  { path: 'admin/experiences', canActivate: [roleGuard], data: { role: 'Admin', experience: true }, loadComponent: () => import('./admin/catalog-admin').then(m => m.CatalogAdmin) },
  { path: 'admin/listings/:id', canActivate: [roleGuard], data: { role: 'Admin', experience: false }, loadComponent: () => import('./admin/catalog-admin').then(m => m.CatalogAdmin) },
  { path: 'admin/listings', canActivate: [roleGuard], data: { role: 'Admin', experience: false }, loadComponent: () => import('./admin/catalog-admin').then(m => m.CatalogAdmin) },
  { path: 'admin/users', canActivate: [roleGuard], data: { role: 'Admin' }, loadComponent: () => import('./admin/users/users').then(module => module.AdminUsers) },
  { path: 'admin/booking-policy', canActivate: [roleGuard], data: { role: 'Admin' }, loadComponent: () => import('./admin/booking-policy').then(module => module.AdminBookingPolicy) },
  { path: 'admin/reports', canActivate: [roleGuard], data: { role: 'Admin' }, loadComponent: () => import('./admin/reports').then(module => module.AdminReports) },
  { path: 'admin/translations', canActivate: [roleGuard], data: { role: 'Admin' }, loadComponent: () => import('./admin/translation-editor').then(module => module.TranslationEditor) },
  { path: 'admin/bookings/:id', canActivate: [roleGuard], data: { role: 'Admin' }, loadComponent: () => import('./admin/booking-details').then(module => module.AdminBookingDetails) },
  { path: 'admin/bookings', canActivate: [roleGuard], data: { role: 'Admin', admin: true }, loadComponent: () => import('./host/bookings/bookings').then(module => module.HostBookings) },
  { path: 'finance/refunds', canActivate: [roleGuard], data: { role: 'Finance' }, loadComponent: () => import('./admin/refunds/refunds').then(module => module.RefundsPage) },
  { path: 'finance/payments', canActivate: [roleGuard], data: { role: 'Finance' }, loadComponent: () => import('./admin/payment-review/payment-review').then(module => module.PaymentReview) },
  { path: 'finance/payouts', canActivate: [roleGuard], data: { role: 'Finance' }, loadComponent: () => import('./admin/payouts/payouts').then(module => module.PayoutsPage) },
  { path: 'finance/corporate', canActivate: [roleGuard], data: { role: 'Finance', finance: true }, loadComponent: () => import('./account/corporate').then(module => module.Corporate) },
  { path: 'finance/disputes', canActivate: [roleGuard], data: { role: 'Finance' }, loadComponent: () => import('./admin/dispute-settlements').then(module => module.DisputeSettlements) },
  { path: 'corporate/contracts', canActivate: [authenticatedGuard], loadComponent: () => import('./account/corporate').then(module => module.Corporate) },
  { path: 'account', pathMatch: 'full', canActivate: [authenticatedGuard], loadComponent: () => import('./account/account-profile').then(module => module.AccountProfile) },
  { path: 'account/login', loadComponent: () => import('./account/account').then(module => module.AccountPage) },
  { path: 'account/forgot-password', loadComponent: () => import('./account/password-reset').then(module => module.PasswordResetPage) },
  { path: 'account/reset-password', loadComponent: () => import('./account/password-reset').then(module => module.PasswordResetPage) },
  { path: 'account/register', loadComponent: () => import('./account/account').then(module => module.AccountPage), data: { register: true } },
  { path: 'account/verification', canActivate: [authenticatedGuard], loadComponent: () => import('./account/verification').then(module => module.VerificationPage) },
  { path: 'account/notifications', canActivate: [authenticatedGuard], loadComponent: () => import('./account/notifications').then(module => module.Notifications) },
  { path: 'admin/kyc', canActivate: [roleGuard], data: { role: 'Admin' }, loadComponent: () => import('./admin/kyc').then(module => module.AdminKycPage) },
  { path: 'stay/:id/amenities', data: { section: 'amenities' }, loadComponent: loadListingSection },
  { path: 'stay/:id/reviews', data: { section: 'reviews' }, loadComponent: loadListingSection },
  { path: 'stay/:id/about', data: { section: 'about' }, loadComponent: loadListingSection },
  { path: 'stay/:id', loadComponent: () => import('./catalog/listing-detail/listing-detail').then(module => module.ListingDetail) },
  { path: 'assistant', loadComponent: () => import('./assistant/assistant').then(module => module.AssistantPage) },
  { path: 'trips', loadComponent: () => import('./trips/trips').then(module => module.Trips) },
  { path: 'trips/:id/review', canActivate: [authenticatedGuard], loadComponent: () => import('./catalog/reviews/guest-review').then(module => module.GuestReview) },
  { path: 'favorites', canActivate: [authenticatedGuard], loadComponent: () => import('./catalog/favorites-page').then(module => module.FavoritesPage) },
  { path: 'support/desk', canActivate: [roleGuard], data: { role: 'Support', staff: true }, loadComponent: () => import('./support/tickets/tickets').then(module => module.Tickets) },
  { path: 'support/disputes', canActivate: [authenticatedGuard], loadComponent: () => import('./support/respondent-cases').then(module => module.RespondentCases) },
  { path: 'support', canActivate: [authenticatedGuard], loadComponent: () => import('./support/tickets/tickets').then(module => module.Tickets) },
  { path: 'offers', canActivate: [authenticatedGuard], loadComponent: () => import('./negotiations/offers').then(module => module.Offers) },
  { path: 'offers/:id', canActivate: [authenticatedGuard], loadComponent: () => import('./negotiations/offers').then(module => module.Offers) },
  { path: 'map', loadComponent: () => import('./catalog/region-map/region-map').then(module => module.RegionMap) },
  { path: 'experiences/reservations', canActivate: [authenticatedGuard], loadComponent: () => import('./experiences/reservations').then(module => module.ExperienceReservations) },
  { path: 'experiences', pathMatch: 'full', redirectTo: '/?view=experiences' },
  { path: 'experiences/:id', loadComponent: () => import('./experiences/experiences').then(module => module.Experiences) },
  { path: 'admin', canActivate: [roleGuard], data: { role: 'Admin' }, loadComponent: () => import('./admin/admin').then(module => module.Admin) },
  { path: '', loadComponent: () => import('./catalog/discover/discover').then(module => module.Discover) },
];



