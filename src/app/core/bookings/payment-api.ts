import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import { shareReplay } from 'rxjs';

export interface PaymentCapabilities { paymob: boolean; simulation: boolean; }
interface Checkout { state: string; url: string | null; }

@Injectable({ providedIn: 'root' })
export class PaymentApi {
  private readonly http = inject(HttpClient);
  private readonly url = '/api/v1/payments';
  readonly capabilities = this.http.get<PaymentCapabilities>(this.url + '/capabilities').pipe(shareReplay(1));
  checkout(id: string, phone: string, experience = false) {
    return this.http.post<Checkout>(this.paymentUrl(id, 'checkout', experience), { phone });
  }
  simulate(id: string, experience = false) { return this.http.post<Checkout>(this.paymentUrl(id, 'simulate', experience), {}); }
  private paymentUrl(id: string, action: string, experience: boolean) {
    const base = experience ? '/api/v1/experiences/reservations' : this.url;
    return base + '/' + encodeURIComponent(id) + '/' + action;
  }
}
