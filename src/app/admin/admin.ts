import { Component } from '@angular/core';
import { RouterLink } from '@angular/router';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { Icon } from '../core/icons/icon';

@Component({ imports: [Icon, RouterLink, TranslatePipe], templateUrl: './admin.html', styleUrl: './admin.css' })
export class Admin {}

