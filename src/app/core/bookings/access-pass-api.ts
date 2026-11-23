import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';

export interface AccessPass { token: string; validFrom: string; expiresAt: string; }
export interface CheckIn { bookingId: string; checkedInAt: string; }

@Injectable({ providedIn: 'root' })
export class AccessPassApi {
  private readonly http = inject(HttpClient);
  private readonly endpoint = '/api/v1/access-passes';
  issue(id: string) { return this.http.get<AccessPass>(this.endpoint + '/' + encodeURIComponent(id)); }
  scan(token: string) { return this.http.post<CheckIn>(this.endpoint + '/check-in', { token }); }
  revoke(id: string) { return this.http.post<void>(this.endpoint + '/' + encodeURIComponent(id) + '/revoke', {}); }
}
