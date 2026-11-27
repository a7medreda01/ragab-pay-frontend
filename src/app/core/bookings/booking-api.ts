import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import type { Refund } from './refund-api';

export interface StayRequest { listingId: string; checkIn: string; checkOut: string; guests: number; couponCode?: string; }
export interface BookingQuote {
  currency: 'EGP'; nights: { date: string; rate: number }[];
  subtotal: number; serviceFee: number; total: number; available: boolean; discount: number;
}
export interface BookingReceipt extends StayRequest {
  id: string; total: number; status: string; createdAt: string; holdExpiresAt: string | null; quote: BookingQuote | null;
  canCancelPaid?: boolean; refund?: Refund | null; reviewEligible?: boolean;
}

@Injectable({ providedIn: 'root' })
export class BookingApi {
  private readonly http = inject(HttpClient);
  private readonly url = '/api/v1/bookings';

  quote(stay: StayRequest) { return this.http.post<BookingQuote>(this.url + '/quote', stay); }
  availability(listingId: string, start: string, end: string) {
    return this.http.get<string[]>(this.url + '/availability', { params: { listingId, start, end } });
  }
  reserve(stay: StayRequest, key: string, total: number) {
    return this.http.post<BookingReceipt>(this.url, stay, {
      headers: { 'Idempotency-Key': key, 'Expected-Total': total.toFixed(2) },
    });
  }
  get(id: string) { return this.http.get<BookingReceipt>(this.url + '/' + encodeURIComponent(id)); }
  list(offset: number, limit: number) {
    return this.http.get<BookingReceipt[]>(this.url, { params: { offset, limit } });
  }
  cancel(id: string) { return this.http.post<BookingReceipt>(this.url + '/' + encodeURIComponent(id) + '/cancel', {}); }
}
