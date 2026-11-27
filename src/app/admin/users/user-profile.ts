import { HttpClient } from '@angular/common/http';
import { ChangeDetectionStrategy, Component, DestroyRef, afterNextRender, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { I18nService } from '../../core/i18n/i18n.service';
import { TranslatePipe } from '../../core/i18n/translate.pipe';
import { Icon } from '../../core/icons/icon';
import { Skeleton } from '../../shared/skeleton/skeleton';

interface Account {
  id: string; email: string; firstName: string; lastName: string; status: string;
  roles: string[]; phone?: string | null; profileImageUrl?: string | null; isIdentityVerified?: boolean;
}
interface RoleEvent { id: number; userId: string; actorId: string; role: string; action: string; occurredAt: string; }
interface UserProfile {
  user: Account;
  bookingsCount: number;
  units: { id: string; name: string; nameEn?: string | null; status: string }[];
  audit: RoleEvent[];
}

@Component({
  imports: [RouterLink, TranslatePipe, Icon, Skeleton],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styleUrl: '../operations.css',
  template: `
<main class="operations admin-management user-profile-page">
  <a class="back-link" routerLink="/admin/users"><app-icon name="back" /> {{ 'roles.title' | translate }}</a>

  @if (loading()) {
    <app-skeleton variant="dashboard" [label]="'state.loading' | translate" />
  } @else if (failed()) {
    <p role="alert" class="problem">{{ 'state.error' | translate }}</p>
    <button type="button" (click)="load()">{{ 'state.retry' | translate }}</button>
  } @else if (profile(); as prof) {
    <header class="up-hero">
      <div class="up-identity">
        @if (prof.user.profileImageUrl) {
          <img class="up-avatar" [src]="prof.user.profileImageUrl" alt="">
        } @else {
          <span class="up-avatar up-initials">{{ initials(prof.user) }}</span>
        }
        <div>
          <div class="up-name-row">
            <h1><bdi>{{ fullName(prof.user) }}</bdi></h1>
            <span class="up-status" [attr.data-active]="prof.user.status === 'Active'">
              {{ prof.user.status === 'Active' ? (ar ? 'نشط' : 'Active') : (prof.user.status === 'Suspended' ? (ar ? 'موقوف' : 'Suspended') : prof.user.status) }}
            </span>
            @if (prof.user.isIdentityVerified) {
              <span class="up-verified"><app-icon name="check" /> {{ ar ? 'هوية موثّقة' : 'Verified' }}</span>
            }
          </div>
          <p class="up-sub"><bdi>{{ prof.user.email }}</bdi> @if (prof.user.phone) { · <bdi>{{ prof.user.phone }}</bdi> }</p>
          <small class="up-id"><bdi>{{ prof.user.id }}</bdi></small>
        </div>
      </div>

      <div class="up-actions">
        @if (prof.user.status === 'Active') {
          <button type="button" class="secondary warn-btn" [disabled]="busy()" (click)="setStatus('Suspended')">
            {{ ar ? 'إيقاف الحساب' : 'Suspend account' }}
          </button>
        } @else if (prof.user.status === 'Suspended') {
          <button type="button" [disabled]="busy()" (click)="setStatus('Active')">
            {{ ar ? 'تفعيل الحساب' : 'Activate account' }}
          </button>
        }

        @if (prof.user.status !== 'Deleted') {
          @if (confirmDelete()) {
            <button type="button" class="danger-btn" [disabled]="busy()" (click)="deleteAccount()">
              {{ ar ? 'تأكيد حذف الحساب' : 'Confirm delete' }}
            </button>
            <button type="button" class="secondary" [disabled]="busy()" (click)="confirmDelete.set(false)">
              {{ 'host.cancel' | translate }}
            </button>
          } @else {
            <button type="button" class="danger-btn" [disabled]="busy()" (click)="confirmDelete.set(true)">
              {{ ar ? 'حذف الحساب' : 'Delete account' }}
            </button>
          }
        }
      </div>
    </header>

    @if (feedback()) { <p class="up-feedback" [class.problem]="actionError()" role="status">{{ feedback() }}</p> }

    <section class="up-kpis">
      <div class="up-kpi"><small>{{ ar ? 'إجمالي الحجوزات' : 'Total bookings' }}</small><strong>{{ prof.bookingsCount }}</strong></div>
      <div class="up-kpi"><small>{{ ar ? 'الوحدات المملوكة' : 'Owned listings' }}</small><strong>{{ prof.units.length }}</strong></div>
      <div class="up-kpi"><small>{{ ar ? 'الأدوار' : 'Roles' }}</small><strong>{{ prof.user.roles.length }}</strong></div>
    </section>

    <section class="up-card">
      <h2>{{ ar ? 'إدارة الصلاحيات والأدوار' : 'Roles & permissions' }}</h2>
      <div class="up-roles-current">
        @for (role of prof.user.roles; track role) {
          <span class="role-pill">{{ ('roles.role.' + role) | translate }}</span>
        }
      </div>
      <div class="actions">
        @for (role of roles; track role) {
          <button type="button" [class.secondary]="!prof.user.roles.includes(role)" [disabled]="busy() || prof.user.status !== 'Active'" (click)="toggleRole(prof.user, role)">
            {{ (prof.user.roles.includes(role) ? 'roles.revoke' : 'roles.grant') | translate }} {{ ('roles.role.' + role) | translate }}
          </button>
        }
      </div>
    </section>

    <section class="up-card up-links">
      <a class="button secondary" routerLink="/admin/bookings" [queryParams]="{accountId: prof.user.id}">{{ 'adminBooking.accountBookings' | translate }}</a>
      @if (prof.user.roles.includes('Host')) {
        <a class="button secondary" [routerLink]="['/admin/owners', prof.user.id]">{{ ar ? 'ملف المالك الكامل' : 'Full owner profile' }}</a>
      }
    </section>

    @if (prof.units.length) {
      <section class="up-card">
        <h2>{{ ar ? 'وحدات المستخدم' : 'User listings' }}</h2>
        <div class="up-list">
          @for (u of prof.units; track u.id) {
            <a [routerLink]="['/admin/listings', u.id]">
              <strong>{{ ar ? u.name : (u.nameEn || u.name) }}</strong>
              <span>{{ ('status.' + u.status) | translate }}</span>
            </a>
          }
        </div>
      </section>
    }

    <section class="up-card">
      <h2>{{ 'roles.audit' | translate }}</h2>
      @if (prof.audit.length) {
        <div class="up-list">
          @for (entry of prof.audit; track entry.id) {
            <div class="up-audit-row">
              <strong>{{ ('roles.action.' + entry.action) | translate }} {{ ('roles.role.' + entry.role) | translate }}</strong>
              <span><bdi>{{ localTime(entry.occurredAt) }}</bdi> · <bdi>{{ entry.actorId }}</bdi></span>
            </div>
          }
        </div>
      } @else {
        <p class="up-muted">{{ 'roles.noEvents' | translate }}</p>
      }
    </section>
  }
</main>`,
  styles: [`
    .back-link { display: inline-flex; align-items: center; gap: 6px; margin-bottom: 14px; font-weight: 650; text-decoration: none; }
    .up-hero { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 16px; padding: 20px; border: 1px solid var(--line); border-radius: 18px; background: var(--surface); box-shadow: var(--shadow-card); }
    .up-identity { display: flex; flex-wrap: wrap; align-items: center; gap: 16px; }
    .up-avatar { width: 72px; height: 72px; border-radius: 50%; object-fit: cover; border: 2px solid #d9e6f0; flex: none; }
    .up-initials { display: grid; place-items: center; background: linear-gradient(135deg, #0d5c8f, #1b7aa8); color: #fff; font-size: 1.4rem; font-weight: 800; }
    .up-name-row { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
    .up-name-row h1 { margin: 0; font-size: clamp(1.3rem, 3vw, 1.75rem); }
    .up-sub { margin: 4px 0 2px; color: var(--muted); }
    .up-id { color: var(--muted); font-size: .78rem; }
    .up-status { padding: 3px 10px; border-radius: 999px; font-size: .78rem; font-weight: 700; background: #fdecec; color: #9a2520; }
    .up-status[data-active="true"] { background: #e6f4ec; color: #166534; }
    .up-verified { display: inline-flex; align-items: center; gap: 4px; padding: 3px 10px; border-radius: 999px; font-size: .78rem; font-weight: 700; background: #eef6fc; color: var(--blue); }
    .up-actions { display: flex; flex-wrap: wrap; gap: 8px; }
    .warn-btn { color: #9a5400 !important; border-color: #f0c36d !important; background: #fffaf0 !important; }
    .danger-btn { color: #a52e28 !important; border-color: #f0b8b5 !important; background: #fff8f8 !important; }
    .up-feedback { padding: 10px 14px; border-radius: 12px; background: #e6f4ec; color: #166534; font-weight: 600; margin-block: 12px; }
    .up-feedback.problem { background: #fdecec; color: #9a2520; }
    .up-kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(140px, 1fr)); gap: 12px; margin-block: 16px; }
    .up-kpi { padding: 14px 16px; border: 1px solid var(--line); border-radius: 14px; background: var(--surface); }
    .up-kpi small { display: block; color: var(--muted); font-size: .82rem; }
    .up-kpi strong { display: block; font-size: 1.5rem; color: var(--navy); margin-top: 4px; }
    .up-card { padding: 18px; border: 1px solid var(--line); border-radius: 16px; background: var(--surface); margin-block: 14px; display: grid; gap: 12px; }
    .up-card h2 { margin: 0; font-size: 1.05rem; }
    .up-roles-current { display: flex; flex-wrap: wrap; gap: 6px; }
    .role-pill { padding: 4px 12px; border-radius: 999px; background: #eef5fa; color: var(--navy); font-weight: 700; font-size: .84rem; }
    .up-links { display: flex; flex-wrap: wrap; gap: 10px; }
    .up-list { display: grid; gap: 8px; }
    .up-list a, .up-audit-row { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 8px; padding: 10px 12px; border: 1px solid var(--line); border-radius: 10px; text-decoration: none; color: var(--ink); }
    .up-list a:hover { border-color: var(--blue); }
    .up-audit-row span, .up-muted { color: var(--muted); font-size: .85rem; margin: 0; }
  `],
})
export class AdminUserProfile {
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  protected readonly i18n = inject(I18nService);
  protected get ar() { return this.i18n.language() === 'ar'; }
  protected readonly roles = ['Host', 'Support', 'Finance'];

  protected readonly profile = signal<UserProfile | null>(null);
  protected readonly loading = signal(true);
  protected readonly failed = signal(false);
  protected readonly busy = signal(false);
  protected readonly confirmDelete = signal(false);
  protected readonly feedback = signal('');
  protected readonly actionError = signal(false);

  private get userId() { return this.route.snapshot.paramMap.get('id') ?? ''; }

  constructor() { afterNextRender(() => this.load()); }

  protected load(): void {
    this.loading.set(true);
    this.failed.set(false);
    this.http.get<UserProfile>('/api/v1/admin/users/' + encodeURIComponent(this.userId))
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: data => { this.profile.set(data); this.loading.set(false); },
        error: () => { this.failed.set(true); this.loading.set(false); },
      });
  }

  protected setStatus(status: 'Active' | 'Suspended'): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.feedback.set('');
    this.actionError.set(false);
    this.http.put<Account>('/api/v1/admin/users/' + encodeURIComponent(this.userId) + '/status', { status })
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => {
          this.busy.set(false);
          this.feedback.set(this.ar ? 'تم تحديث حالة الحساب' : 'Account status updated');
          this.load();
        },
        error: () => {
          this.busy.set(false);
          this.actionError.set(true);
          this.feedback.set(this.ar ? 'تعذّر تحديث حالة الحساب' : 'Could not update status');
        },
      });
  }

  protected deleteAccount(): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.feedback.set('');
    this.actionError.set(false);
    this.http.delete('/api/v1/admin/users/' + encodeURIComponent(this.userId))
      .pipe(takeUntilDestroyed(this.destroy)).subscribe({
        next: () => { void this.router.navigate(['/admin/users']); },
        error: () => {
          this.busy.set(false);
          this.actionError.set(true);
          this.feedback.set(this.ar ? 'تعذّر حذف الحساب' : 'Could not delete account');
        },
      });
  }

  protected toggleRole(account: Account, role: string): void {
    if (this.busy()) return;
    this.busy.set(true);
    this.feedback.set('');
    this.actionError.set(false);
    const endpoint = '/api/v1/admin/users/' + encodeURIComponent(account.id) + '/roles';
    const req = account.roles.includes(role)
      ? this.http.delete(endpoint + '/' + encodeURIComponent(role))
      : this.http.post(endpoint, { role });
    req.pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: () => {
        this.busy.set(false);
        this.feedback.set(this.ar ? 'تم تحديث الصلاحيات' : 'Roles updated');
        this.load();
      },
      error: () => {
        this.busy.set(false);
        this.actionError.set(true);
        this.feedback.set(this.ar ? 'تعذّر تحديث الصلاحيات' : 'Could not update roles');
      },
    });
  }

  protected initials(account: Account): string {
    const f = account.firstName?.trim().charAt(0) ?? '';
    const l = account.lastName?.trim().charAt(0) ?? '';
    return (f + l).toUpperCase() || account.email.charAt(0).toUpperCase();
  }

  protected fullName(account: Account): string {
    return (account.firstName + ' ' + account.lastName).trim() || account.email;
  }

  protected localTime(utc: string): string {
    return new Intl.DateTimeFormat(this.ar ? 'ar-EG' : 'en-EG', {
      timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short',
    }).format(new Date(utc));
  }
}
