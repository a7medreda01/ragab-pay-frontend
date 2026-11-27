import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';

export interface Payout {
  id: string;
  hostId: string;
  hostName: string;
  amount: number;
  simulation: boolean;
  requestedAt: string;
  state: 'Pending' | 'Processing' | 'Simulated' | 'Recorded' | 'Rejected';
  assignedToCaller: boolean;
  providerReference: string | null;
  payoutMethod: string;
  payoutDestination: string;
  adminNote: string | null;
  reviewedAt: string | null;
}

@Injectable({ providedIn: 'root' })
export class PayoutApi {
  private readonly http = inject(HttpClient);
  private readonly host = '/api/v1/host/payouts';
  private readonly finance = '/api/v1/finance/payouts';

  history(offset: number) {
    return this.http.get<Payout[]>(this.host, { params: { offset } });
  }

  request(requestId: string, amount: number, method: string, destination: string) {
    return this.http.post<Payout>(this.host, {
      requestId,
      simulation: false,
      expectedAmount: amount,
      amount,
      method,
      destination,
    });
  }

  queue(offset: number, includeClosed = true) {
    return this.http.get<Payout[]>(this.finance, { params: { offset, includeClosed } });
  }

  claim(id: string) {
    return this.http.post<Payout>(this.finance + '/' + encodeURIComponent(id) + '/claim', {});
  }

  review(id: string, approve: boolean, note: string, reference?: string) {
    return this.http.post<Payout>(this.finance + '/' + encodeURIComponent(id) + '/review', {
      approve,
      note: note.trim() || null,
      reference: reference?.trim() || null,
    });
  }

  record(id: string, reference: string, amount: number) {
    return this.http.post<Payout>(this.finance + '/' + encodeURIComponent(id) + '/record', { reference, amount });
  }
}
