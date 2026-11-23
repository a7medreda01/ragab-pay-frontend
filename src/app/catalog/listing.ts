import type { PublicMapPoint } from '../core/maps/region-map-api';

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
  rating?: number | null;
  mapPoint?: PublicMapPoint | null;
}

