import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import { StayRequest } from './booking-api';

export interface Offer {
  id: string; listingId: string; checkIn: string; checkOut: string; guests: number;
  subtotal: number; state: string; expiresAt: string; isHost: boolean; version: number;
  bookingId: string | null; heldTotal: number | null;
}
export interface OfferMessage { id: number; text: string; mine: boolean; sentAt: string; }
export interface OfferSetting {
  enabled: boolean;
  minimumSubtotal: number;
  minWeeklySubtotal?: number | null;
  minMonthlySubtotal?: number | null;
  minYearlySubtotal?: number | null;
}

@Injectable({ providedIn: 'root' })
export class NegotiationApi {
  private readonly http = inject(HttpClient);
  private readonly endpoint = '/api/v1/negotiations';

  enabled(listing: string) { return this.http.get<{ enabled: boolean }>(this.endpoint + '/enabled/' + encodeURIComponent(listing)); }
  settings(listing: string) { return this.http.get<OfferSetting>(this.settingsUrl(listing)); }
  saveSettings(listing: string, setting: OfferSetting) { return this.http.put<void>(this.settingsUrl(listing), setting); }
  create(stay: StayRequest, subtotal: number) { return this.http.post<Offer>(this.endpoint, { ...stay, subtotal }); }
  list(offset: number) { return this.http.get<Offer[]>(this.endpoint, { params: { offset } }); }
  get(id: string) { return this.http.get<Offer>(this.offerUrl(id)); }
  respond(offer: Offer, action: string, subtotal?: number) {
    return this.http.post<Offer>(this.offerUrl(offer.id) + '/respond', { action, version: offer.version, subtotal });
  }
  proceedToPayment(id: string) {
    return this.http.post<Offer>(this.offerUrl(id) + '/checkout', {});
  }
  messages(id: string, before?: number) {
    return this.http.get<OfferMessage[]>(this.offerUrl(id) + '/messages', {
      params: before === undefined ? {} : { before },
    });
  }
  send(id: string, text: string) {
    return this.http.post<OfferMessage>(this.offerUrl(id) + '/messages', { text });
  }
  private offerUrl(id: string) { return this.endpoint + '/' + encodeURIComponent(id); }
  private settingsUrl(id: string) { return this.endpoint + '/settings/' + encodeURIComponent(id); }
}
