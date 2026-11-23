import { Component, inject } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { AuthService } from '../core/auth/auth.service';
import { I18nService } from '../core/i18n/i18n.service';
import { Icon } from '../core/icons/icon';
@Component({ imports:[RouterLink,TranslatePipe,Icon], templateUrl:'./account-profile.html', styleUrl:'./account-profile.css' })
export class AccountProfile { protected readonly auth=inject(AuthService); protected readonly i18n=inject(I18nService); private readonly router=inject(Router); async logout(){await this.auth.logout();await this.router.navigateByUrl('/account/login');} }
