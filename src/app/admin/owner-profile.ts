import { HttpClient } from '@angular/common/http';
import { Component, afterNextRender, inject, signal } from '@angular/core';
import { RouterLink, ActivatedRoute } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { I18nService } from '../core/i18n/i18n.service';

interface OwnerProfile {
  owner: { firstName: string; lastName: string; email: string; phone?: string; status: string; isIdentityVerified: boolean; profileImageUrl?: string };
  units: { id: string; name: string; nameEn?: string; status: string }[];
  bookings: number;
}

@Component({
  imports: [RouterLink, TranslatePipe],
  template: `
  <main class="owner-profile">
    <a routerLink="/admin/listings">{{'host.reviewTitle'|translate}}</a>
    @if(profile();as data){
      <header>
        @if(data.owner.profileImageUrl){<img [src]="data.owner.profileImageUrl" alt="">}
        <div><small>{{ar?'ملف المالك':'Owner profile'}}</small><h1>{{data.owner.firstName}} {{data.owner.lastName}}</h1></div>
      </header>
      <section class="metrics">
        <div><strong>{{data.units.length}}</strong>{{ar?'إجمالي الوحدات':'Total listings'}}</div>
        <div><strong>{{published(data)}}</strong>{{ar?'الوحدات المنشورة':'Published listings'}}</div>
        <div><strong>{{data.bookings}}</strong>{{ar?'إجمالي الحجوزات':'Total bookings'}}</div>
      </section>
      <section class="sheet">
        <h2>{{ar?'معلومات الحساب':'Account information'}}</h2>
        <dl>
          <dt>{{'account.email'|translate}}</dt><dd><bdi>{{data.owner.email}}</bdi></dd>
          <dt>{{ar?'الموبايل':'Phone'}}</dt><dd><bdi>{{data.owner.phone || '—'}}</bdi></dd>
          <dt>{{ar?'الحساب':'Account status'}}</dt><dd>{{('status.'+data.owner.status)|translate}}</dd>
          <dt>{{ar?'التحقق من الهوية':'Identity verification'}}</dt><dd>{{data.owner.isIdentityVerified?(ar?'تم التحقق':'Verified'):(ar?'لم يتم التحقق':'Unverified')}}</dd>
        </dl>
      </section>
      <section class="sheet">
        <h2>{{ar?'وحدات المالك':'Owner listings'}}</h2>
        @for(unit of data.units;track unit.id){
          <a class="unit" [routerLink]="['/admin/listings',unit.id]"><strong>{{ar?unit.name:(unit.nameEn || unit.name)}}</strong><span>{{('status.'+unit.status)|translate}}</span></a>
        } @empty {<p>{{'host.empty'|translate}}</p>}
      </section>
    } @else if(failed()) {<p role="alert">{{'state.error'|translate}}</p>}
    @else {<p role="status">{{'state.loading'|translate}}</p>}
  </main>`,
  styles: [`
    .owner-profile{max-width:960px;margin:auto;padding:clamp(14px,3vw,30px);display:grid;gap:16px}
    header,.sheet,.metrics div{padding:18px;border-radius:16px;background:white;border:1px solid var(--line)}
    header{display:flex;align-items:center;gap:16px}header img{inline-size:64px;aspect-ratio:1;object-fit:cover;border-radius:50%}
    h1,h2{margin:0}h2{font-size:1.1rem}
    .metrics{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(145px,100%),1fr));gap:10px}
    .metrics strong{display:block;font-size:1.6rem;color:var(--blue)}
    dl{display:grid;grid-template-columns:max-content minmax(0,1fr);gap:8px 14px}dd{margin:0;overflow-wrap:anywhere}
    .unit{display:flex;justify-content:space-between;gap:10px;padding-block:12px;border-block-end:1px solid var(--line)}
  `],
})
export class AdminOwnerProfile {
  private readonly route = inject(ActivatedRoute);
  private readonly http = inject(HttpClient);
  private readonly i18n = inject(I18nService);
  protected readonly profile = signal<OwnerProfile | null>(null);
  protected readonly failed = signal(false);
  protected get ar() { return this.i18n.language() === 'ar'; }
  protected published(data: OwnerProfile) { return data.units.filter(unit => unit.status === 'Published').length; }

  constructor() {
    afterNextRender(() => {
      const id = this.route.snapshot.paramMap.get('id') ?? '';
      this.http.get<OwnerProfile>('/api/v1/admin/owners/' + encodeURIComponent(id))
        .subscribe({next: data => this.profile.set(data), error: () => this.failed.set(true)});
    });
  }
}
