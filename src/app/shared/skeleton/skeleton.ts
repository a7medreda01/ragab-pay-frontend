import { ChangeDetectionStrategy, Component, input } from '@angular/core';
export type SkeletonVariant = 'cards' | 'detail' | 'rows' | 'table' | 'dashboard' | 'review' | 'map' | 'form';
@Component({ selector: 'app-skeleton', changeDetection: ChangeDetectionStrategy.OnPush, templateUrl: './skeleton.html', styleUrl: './skeleton.css' })
export class Skeleton { readonly variant = input<SkeletonVariant>('rows'); readonly label = input('Loading'); readonly count = input(4); protected readonly items = (n: number) => Array.from({length:n}); }
