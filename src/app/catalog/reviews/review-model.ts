export const criteria = ['cleanliness', 'accuracy', 'communication', 'location', 'checkIn', 'value'] as const;
export type Criterion = typeof criteria[number];
export interface ReviewSummary extends Record<Criterion, { average: number; topCount: number }> {
  count: number;
  average: number;
  distribution: { stars: number; count: number }[];
}
export interface Review extends Record<Criterion, number> {
  id: string;
  overall: number;
  comment: string;
  createdAt: string;
  hostReply: string | null;
  isDemo?: boolean;
  guestName?: string | null;
}
