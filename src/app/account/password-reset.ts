import { Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { AuthService } from '../core/auth/auth.service';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
@Component({imports:[FormsModule,RouterLink,TranslatePipe],templateUrl:'./password-reset.html',styleUrls:['./account.css','./password-reset.css']})
export class PasswordResetPage { private readonly route=inject(ActivatedRoute);private readonly auth=inject(AuthService);protected readonly i18n=inject(I18nService);protected readonly resetting=this.route.snapshot.routeConfig?.path==='account/reset-password';protected readonly token=this.route.snapshot.queryParamMap.get('token')??'';protected email='';protected password='';protected busy=signal(false);protected message=signal('');protected error=signal('');async submit(){this.busy.set(true);this.error.set('');this.message.set('');try{if(this.resetting){if(!this.token)throw new Error('invalid');await this.auth.resetPassword(this.token,this.password);this.message.set(this.i18n.text('account.passwordChanged'));}else{await this.auth.requestPasswordReset(this.email);this.message.set(this.i18n.text('account.resetSent'));}}catch{this.error.set(this.i18n.text(this.resetting?'account.resetInvalid':'account.failure'));}finally{this.busy.set(false);}}}
