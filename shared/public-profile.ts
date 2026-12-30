export interface PublicProfileRow {
  id: string; slug: string; public_name: string; bio: string | null
  experience_years: number | null; indicative_pricing: string | null
  primary_category_id: string; primary_neighborhood_id: string; whatsapp_phone: string
}
export interface Verification { artisan_id: string; type: string; status: string; superseded_at: string | null }
export interface PaidSubscription {
  artisan_id: string; starts_at: string; ends_at: string; cancelled_at: string | null
  payment: { artisan_id: string; status: string } | null
}
export function badgeEligibility(id: string, verifications: Verification[], subscriptions: PaidSubscription[], now = Date.now()) {
  const checked = (type: string) => verifications.some(v => v.artisan_id === id && v.type === type && v.status === 'APPROVED' && v.superseded_at === null)
  return {
    identity_checked: checked('IDENTITY'), professional_document_checked: checked('PROFESSIONAL_DOCUMENT'),
    sponsored: subscriptions.some(s => s.artisan_id === id && s.cancelled_at === null
      && Date.parse(s.starts_at) <= now && now < Date.parse(s.ends_at)
      && s.payment?.status === 'CONFIRMED' && s.payment.artisan_id === id),
  }
}
export function mapPublicProfile(row: PublicProfileRow, badges: ReturnType<typeof badgeEligibility>, reviews: { rating: number; status: string }[], photos: string[]) {
  const published = reviews.filter(r => r.status === 'PUBLISHED')
  return {
    id: row.id, slug: row.slug, public_name: row.public_name, bio: row.bio,
    experience_years: row.experience_years, indicative_pricing: row.indicative_pricing,
    primary_category_id: row.primary_category_id, primary_neighborhood_id: row.primary_neighborhood_id,
    whatsapp_phone: row.whatsapp_phone,
    identity_checked: badges.identity_checked, professional_document_checked: badges.professional_document_checked, sponsored: badges.sponsored,
    rating_avg: published.length ? published.reduce((sum, r) => sum + r.rating, 0) / published.length : null,
    rating_count: published.length, photos,
  }
}
