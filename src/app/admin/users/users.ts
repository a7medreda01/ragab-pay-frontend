import { Skeleton } from '../../shared/skeleton/skeleton';
import { HttpClient, HttpParams } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';

interface Account { id: string; email: string; firstName: string; lastName: string; status: string; roles: string[]; }
interface RoleEvent { id: number; userId: string; actorId: string; role: string; action: string; occurredAt: string; }

@Component({
  imports: [RouterLink, TranslatePipe, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './users.html',
  styleUrls: ['../operations.css', './users.css'],
})
export class AdminUsers {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly route = inject(ActivatedRoute);
  private readonly url = '/api/v1/admin/users';
  private readonly i18n = inject(I18nService);
  protected readonly roles = ['Host', 'Support', 'Finance'];
  protected readonly users = signal<Account[]>([]);
  protected readonly events = signal<RoleEvent[]>([]);
  protected readonly term = signal('');
  protected readonly target = signal<string | null>(null);
  protected readonly userOffset = signal(0);
  protected readonly auditOffset = signal(0);
  protected readonly userMore = signal(false);
  protected readonly auditMore = signal(false);
  protected readonly busy = signal(false);
  protected readonly userLoading = signal(true);
  protected readonly auditLoading = signal(true);
  protected readonly status = signal('');
  protected readonly userError = signal(false);
  protected readonly auditError = signal(false);

  constructor() {
    afterNextRender(() => {
      const search = this.route.snapshot.queryParamMap.get('search')?.trim() ?? '';
      if (search) { this.term.set(search); this.target.set(search); }
      this.loadUsers(0); this.loadAudit(0);
    });
  }

  protected search(event: SubmitEvent, term: string): void {
    event.preventDefault();
    this.term.set(term.trim());
    this.loadUsers(0);
  }

  protected loadUsers(offset: number): void {
    this.userError.set(false);
    this.userLoading.set(true);
    this.http.get<Account[]>(this.url, { params: { search: this.term(), offset } })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: rows => {
          this.users.set(rows.slice(0, 20)); this.userMore.set(rows.length > 20);
          this.userOffset.set(offset); this.userLoading.set(false);
        },
        error: () => { this.userError.set(true); this.userLoading.set(false); },
      });
  }

  protected audit(id: string | null): void {
    this.target.set(id);
    this.loadAudit(0);
  }

  protected loadAudit(offset: number): void {
    this.auditError.set(false);
    this.auditLoading.set(true);
    let params = new HttpParams().set('offset', offset);
    const target = this.target();
    if (target) params = params.set('userId', target);
    this.http.get<RoleEvent[]>(this.url + '/role-audit', { params })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: rows => {
          this.events.set(rows.slice(0, 20)); this.auditMore.set(rows.length > 20);
          this.auditOffset.set(offset); this.auditLoading.set(false);
        },
        error: () => { this.auditError.set(true); this.auditLoading.set(false); },
      });
  }

  protected setRole(account: Account, role: string): void {
    if (this.busy()) return;
    this.status.set('');
    this.busy.set(true);
    const endpoint = this.url + '/' + encodeURIComponent(account.id) + '/roles';
    const request = account.roles.includes(role)
      ? this.http.delete(endpoint + '/' + encodeURIComponent(role))
      : this.http.post(endpoint, { role });
    request.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => {
        this.status.set('roles.saved'); this.busy.set(false);
        this.loadUsers(this.userOffset()); this.audit(account.id);
      },
      error: () => { this.status.set('roles.failed'); this.busy.set(false); this.loadUsers(this.userOffset()); },
    });
  }

  protected localTime(value: string): string {
    return new Intl.DateTimeFormat(this.i18n.language() === 'ar' ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short'
    }).format(new Date(value));
  }
}
