import { HttpClient, HttpParams } from '@angular/common/http';
import { effect, inject, Injectable, signal } from '@angular/core';
import { firstValueFrom } from 'rxjs';
import { Listing } from '../../catalog/listing';
import { AuthService } from '../auth/auth.service';

@Injectable({ providedIn: 'root' })
export class FavoritesService {
  private readonly http = inject(HttpClient);
  private readonly auth = inject(AuthService);
  private readonly base = '/api/v1/favorites';
  private readonly ids = signal<ReadonlySet<string>>(new Set());
  private readonly pending = signal<ReadonlySet<string>>(new Set());
  private readonly ready = signal(false);
  private readonly localChanges = new Map<string, boolean>();

  constructor() {
    effect(onCleanup => {
      const owner = this.auth.user()?.userId;
      this.ids.set(new Set());
      this.pending.set(new Set());
      this.localChanges.clear();
      this.ready.set(!owner);
      if (!owner) return;
      const load = this.http.get<string[]>(this.base + '/ids').subscribe({
        next: ids => {
          const saved = new Set(ids);
          for (const [id, value] of this.localChanges) {
            if (value) saved.add(id);
            else saved.delete(id);
          }
          this.ids.set(saved);
          this.ready.set(true);
        },
        error: () => this.ready.set(true),
      });
      onCleanup(() => load.unsubscribe());
    });
  }

  has(id: string): boolean { return this.ids().has(id); }
  isPending(id: string): boolean { return !this.ready() || this.pending().has(id); }

  list(language: 'ar' | 'en', offset: number) {
    return this.http.get<Listing[]>(this.base, {
      params: new HttpParams().set('language', language).set('offset', offset),
    });
  }

  async set(id: string, saved: boolean): Promise<void> {
    const owner = this.auth.user()?.userId;
    if (!owner || this.pending().has(id)) return;
    this.pending.update(ids => new Set(ids).add(id));
    const url = this.base + '/' + encodeURIComponent(id);
    try {
      await firstValueFrom(saved ? this.http.put(url, null) : this.http.delete(url));
      if (owner !== this.auth.user()?.userId) return;
      if (!this.ready()) this.localChanges.set(id, saved);
      this.ids.update(ids => {
        const next = new Set(ids);
        if (saved) next.add(id);
        else next.delete(id);
        return next;
      });
    } finally {
      if (owner === this.auth.user()?.userId)
        this.pending.update(ids => new Set([...ids].filter(item => item !== id)));
    }
  }
}
