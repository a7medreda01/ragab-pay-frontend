import type { PublicMapPoint } from '../core/maps/region-map-api';
import type { Review, ReviewSummary } from './reviews/review-model';

export interface Listing {
  id: string;
  name: string;
  location: string;
  category: string;
  description: string;
  nightlyRate: number;
  guests: number;
  imageUrl: string;
  galleryUrls?: string[] | null;
  ownerVerified?: boolean;
  bedrooms?: number | null;
  beds?: number | null;
  bathrooms?: number | null;
  amenities?: string[] | null;
  reviewCount?: number;
  reviewPreview?: { items: Review[]; summary: ReviewSummary | null } | null;
  rating?: number | null;
  mapPoint?: PublicMapPoint | null;
  address?: string | null;
  weekendNightlyRate?: number | null;
  weeklyRate?: number | null;
  monthlyRate?: number | null;
  yearlyRate?: number | null;
  defaultPricePeriod?: 'Night' | 'Week' | 'Month' | 'Year' | null;
}

export function listingDisplayPrice(item: Pick<Listing, 'nightlyRate' | 'weeklyRate' | 'monthlyRate' | 'yearlyRate' | 'defaultPricePeriod'>, ar: boolean): { amount: number; unit: string } {
  const p = item.defaultPricePeriod;
  if (p === 'Week' && item.weeklyRate && item.weeklyRate > 0) return { amount: item.weeklyRate, unit: ar ? 'أسبوع' : 'week' };
  if (p === 'Month' && item.monthlyRate && item.monthlyRate > 0) return { amount: item.monthlyRate, unit: ar ? 'شهر' : 'month' };
  if (p === 'Year' && item.yearlyRate && item.yearlyRate > 0) return { amount: item.yearlyRate, unit: ar ? 'سنة' : 'year' };
  return { amount: item.nightlyRate, unit: ar ? 'ليلة' : 'night' };
}

