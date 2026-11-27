import { Injectable, signal } from '@angular/core';
import { StayRequest } from '../../core/bookings/booking-api';

export interface StayPaymentIntent {
  kind: 'stay';
  title: string;
  subtitle: string;
  returnUrl: string;
  subtotal: number;
  serviceFee: number;
  total: number;
  idempotencyKey: string;
  stay: StayRequest;
}

export interface ServicePaymentIntent {
  kind: 'service';
  title: string;
  subtitle: string;
  returnUrl: string;
  subtotal: number;
  serviceFee: number;
  total: number;
  activityId: string;
  slotId: string;
  attendees: number;
  idempotencyKey: string;
}

export type PaymentIntent = StayPaymentIntent | ServicePaymentIntent;

const STORAGE_KEY = 'ragab_pending_payment_intent';

@Injectable({ providedIn: 'root' })
export class PaymentIntentService {
  readonly current = signal<PaymentIntent | null>(this.read());

  set(intent: PaymentIntent): void {
    this.current.set(intent);
    if (typeof sessionStorage !== 'undefined') {
      sessionStorage.setItem(STORAGE_KEY, JSON.stringify(intent));
    }
  }

  clear(): void {
    this.current.set(null);
    if (typeof sessionStorage !== 'undefined') {
      sessionStorage.removeItem(STORAGE_KEY);
    }
  }

  private read(): PaymentIntent | null {
    if (typeof sessionStorage === 'undefined') return null;
    try {
      const raw = sessionStorage.getItem(STORAGE_KEY);
      return raw ? (JSON.parse(raw) as PaymentIntent) : null;
    } catch {
      return null;
    }
  }
}
