import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';

export interface Refund {
  bookingId: string;
  amount: number;
  state: 'Quote' | 'Pending' | 'Processing' | 'Recorded' | 'Simulated' | 'NoRefund';
  assignedToCaller: boolean;
  originalTransactionId: number | null;
}

@Injectable({ providedIn: 'root' })
export class RefundApi {
  private readonly http = inject(HttpClient);
  private readonly finance = '/api/v1/finance/refunds';

  preview(id: string) { return this.http.get<Refund>(this.path(id)); }
  cancel(id: string, amount: number) { return this.http.post<Refund>(this.path(id), { amount }); }
  queue(offset: number) { return this.http.get<Refund[]>(this.finance, { params: { offset } }); }
  claim(id: string) { return this.http.post<Refund>(this.finance + '/' + encodeURIComponent(id) + '/claim', {}); }
  record(id: string, transactionId: number, amount: number) {
    return this.http.post<Refund>(this.finance + '/' + encodeURIComponent(id) + '/record', { transactionId, amount });
  }
  private path(id: string) { return '/api/v1/bookings/' + encodeURIComponent(id) + '/refund'; }
}
