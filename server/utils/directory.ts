import { createError } from 'h3'
import { badgeEligibility, mapPublicProfile, type PublicProfileRow, type Verification, type PaidSubscription } from '../../shared/public-profile'
import { dbError, type Database } from './api'

export const publicMediaBucket = 'approved-media'
export const catalogFields = {
  cities: 'id,name,slug,is_listed,accepts_requests,sort_order',
  neighborhoods: 'id,city_id,name,slug,is_active,sort_order',
  categories: 'id,label,slug,icon,is_active,sort_order',
} as const
type City = { id: string; name: string; slug: string; is_listed: boolean; accepts_requests: boolean; sort_order: number }
type Neighborhood = { id: string; city_id: string; name: string; slug: string; is_active: boolean; sort_order: number }
type Category = { id: string; label: string; slug: string; icon: string | null; is_active: boolean; sort_order: number }

// Bounded pilot projection: never silently truncate at Supabase's default row cap.
// Fail closed at capacity until a database-side paginated projection replaces this.
export async function readRows<T>(db: Database, table: string, columns: string, configure?: (query: ReturnType<ReturnType<Database['from']>['select']>) => ReturnType<ReturnType<Database['from']>['select']>): Promise<T[]> {
  const rows: T[] = []
  for (let offset = 0; offset <= 5000; offset += 500) {
    let query = db.from(table).select<string, unknown>(columns).order(table === 'artisan_categories' || table === 'artisan_neighborhoods' ? 'artisan_id' : 'id')
    if (table === 'artisan_categories') query = query.order('category_id')
    if (table === 'artisan_neighborhoods') query = query.order('neighborhood_id')
    if (configure) query = configure(query)
    const result = await query.range(offset, offset + 499)
    dbError(result.error)
    const batch = (result.data || []) as unknown as T[]
    if (offset === 5000 && batch.length) throw createError({ statusCode: 503, statusMessage: 'Pilot directory capacity exceeded. Deploy a database-side public projection.' })
    rows.push(...batch)
    if (batch.length < 500) return rows
  }
  return rows
}
export async function loadCatalog(db: Database, admin = false) {
  const [cities, neighborhoods, categories] = await Promise.all([
    readRows<City>(db, 'cities', catalogFields.cities),
    readRows<Neighborhood>(db, 'neighborhoods', catalogFields.neighborhoods),
    readRows<Category>(db, 'categories', catalogFields.categories),
  ])
  const visibleCities = admin ? cities : cities.filter(c => c.is_listed)
  const ids = new Set(visibleCities.map(c => c.id))
  const ordered = <T extends { sort_order: number; id: string }>(rows: T[]) => rows.sort((a, b) => a.sort_order - b.sort_order || a.id.localeCompare(b.id))
  return {
    cities: ordered(visibleCities),
    neighborhoods: ordered(admin ? neighborhoods : neighborhoods.filter(n => n.is_active && ids.has(n.city_id))),
    categories: ordered(admin ? categories : categories.filter(c => c.is_active)),
  }
}
export const artisanFields = 'id,slug,public_name,bio,experience_years,indicative_pricing,primary_category_id,primary_neighborhood_id,whatsapp_phone'
export async function publicDirectory(db: Database, filters: { city?: string; neighborhood?: string; category?: string; slug?: string }) {
  const catalog = await loadCatalog(db)
  const neighborhoods = new Map(catalog.neighborhoods.map(n => [n.id, n]))
  const categories = new Set(catalog.categories.map(c => c.id))
  if ((filters.city && !catalog.cities.some(c => c.id === filters.city))
    || (filters.neighborhood && (!neighborhoods.has(filters.neighborhood) || (filters.city && neighborhoods.get(filters.neighborhood)?.city_id !== filters.city)))
    || (filters.category && !categories.has(filters.category))) return []
  const [artisans, categoryLinks, neighborhoodLinks] = await Promise.all([
    readRows<PublicProfileRow>(db, 'artisans', artisanFields, q => {
      q = q.eq('status', 'APPROVED').eq('is_active', true)
      return filters.slug ? q.eq('slug', filters.slug) : q
    }),
    readRows<{ artisan_id: string; category_id: string }>(db, 'artisan_categories', 'artisan_id,category_id', q => q.eq('is_approved', true)),
    readRows<{ artisan_id: string; neighborhood_id: string }>(db, 'artisan_neighborhoods', 'artisan_id,neighborhood_id'),
  ])
  const eligible = artisans.map(row => {
    const category_ids = [...new Set([row.primary_category_id, ...categoryLinks.filter(l => l.artisan_id === row.id).map(l => l.category_id)])].filter(id => categories.has(id))
    const neighborhood_ids = [...new Set([row.primary_neighborhood_id, ...neighborhoodLinks.filter(l => l.artisan_id === row.id).map(l => l.neighborhood_id)])].filter(id => neighborhoods.has(id))
    return { row, category_ids, neighborhood_ids }
  }).filter(a => a.category_ids.length && a.neighborhood_ids.length
    && (!filters.category || a.category_ids.includes(filters.category))
    && (!filters.neighborhood || a.neighborhood_ids.includes(filters.neighborhood))
    && (!filters.city || a.neighborhood_ids.some(id => neighborhoods.get(id)?.city_id === filters.city)))
  if (!eligible.length) return []
  const [verifications, subscriptions, reviews, media] = await Promise.all([
    readRows<Verification>(db, 'artisan_verifications', 'id,artisan_id,type,status,superseded_at', q => q.eq('status', 'APPROVED').is('superseded_at', null)),
    readRows<PaidSubscription>(db, 'subscriptions', 'id,artisan_id,starts_at,ends_at,cancelled_at,payment:payments!inner(artisan_id,status)', q => q.is('cancelled_at', null).lte('starts_at', new Date().toISOString()).gt('ends_at', new Date().toISOString())),
    readRows<{ artisan_id: string; rating: number; status: string }>(db, 'reviews', 'id,artisan_id,rating,status', q => q.eq('status', 'PUBLISHED')),
    readRows<{ artisan_id: string; bucket: string; object_path: string; sort_order: number }>(db, 'artisan_media', 'id,artisan_id,bucket,object_path,sort_order', q => q.eq('status', 'PUBLISHED').eq('bucket', publicMediaBucket)),
  ])
  const now = Date.now()
  // Daily deterministic rotation within sponsorship priority; never imply availability.
  const day = Math.floor(now / 86400000)
  const rotation = (id: string) => Array.from(id).reduce((hash, char) => (hash * 31 + char.charCodeAt(0)) >>> 0, day)
  return eligible.map(a => ({
    profile: mapPublicProfile(a.row, badgeEligibility(a.row.id, verifications, subscriptions, now), reviews.filter(r => r.artisan_id === a.row.id),
      media.filter(m => m.artisan_id === a.row.id).sort((x, y) => x.sort_order - y.sort_order).slice(0, 5)
        .map(m => db.storage.from(publicMediaBucket).getPublicUrl(m.object_path).data.publicUrl)),
    category_ids: a.category_ids, neighborhood_ids: a.neighborhood_ids,
  })).sort((a, b) => Number(b.profile.sponsored) - Number(a.profile.sponsored) || rotation(a.profile.id) - rotation(b.profile.id) || a.profile.id.localeCompare(b.profile.id))
}
