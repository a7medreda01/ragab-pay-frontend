import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';

export interface Payout {
  id: string; hostId: string; amount: number; simulation: boolean; requestedAt: string;
  state: 'Pending' | 'Processing' | 'Simulated' | 'Recorded'; assignedToCaller: boolean; providerReference: string | null;
}

@Injectable({ providedIn: 'root' })
export class PayoutApi {
  private readonly http = inject(HttpClient);
  private readonly host = '/api/v1/host/payouts';
  private readonly finance = '/api/v1/finance/payouts';
  history(offset: number) { return this.http.get<Payout[]>(this.host, { params: { offset } }); }
  request(requestId: string, simulation: boolean, expectedAmount: number) {
    return this.http.post<Payout>(this.host, { requestId, simulation, expectedAmount });
  }
  queue(offset: number) { return this.http.get<Payout[]>(this.finance, { params: { offset } }); }
  claim(id: string) { return this.http.post<Payout>(this.finance + '/' + encodeURIComponent(id) + '/claim', {}); }
  record(id: string, reference: string, amount: number) {
    return this.http.post<Payout>(this.finance + '/' + encodeURIComponent(id) + '/record', { reference, amount });
  }
}
