import { describe, expect, it, vi } from 'vitest'
import type { Database } from '../../server/utils/api'

vi.mock('../../server/utils/api', () => ({
  dbError: (error: unknown) => { if (error) throw Object.assign(new Error('Database unavailable'), { statusCode: 503 }) },
}))
import { loadCatalog, publicDirectory, readRows } from '../../server/utils/directory'

type Row = Record<string, unknown>
function database(tables: Record<string, Row[]>) {
  const selections: { table: string; fields: string }[] = []
  const db = {
    from(table: string) {
      let rows = [...(tables[table] || [])]
      const query = {
        select(fields: string) { selections.push({ table, fields }); return query },
        order() { return query },
        eq(field: string, value: unknown) { rows = rows.filter(r => r[field] === value); return query },
        is(field: string, value: unknown) { rows = rows.filter(r => r[field] === value); return query },
        lte(field: string, value: string) { rows = rows.filter(r => String(r[field]) <= value); return query },
        gt(field: string, value: string) { rows = rows.filter(r => String(r[field]) > value); return query },
        async range(start: number, end: number) { return { data: rows.slice(start, end + 1), error: null } },
      }
      return query
    },
    storage: { from: (bucket: string) => ({ getPublicUrl: (path: string) => ({ data: { publicUrl: `https://storage.test/${bucket}/${path}` } }) }) },
  }
  return { db: db as unknown as Database, selections }
}
function fixtures(): Record<string, Row[]> {
  return {
    cities: [
      { id: 'city', is_listed: true, accepts_requests: false, sort_order: 0 },
      { id: 'hidden-city', is_listed: false, accepts_requests: true, sort_order: 1 },
    ],
    neighborhoods: [
      { id: 'primary-zone', city_id: 'hidden-city', is_active: true, sort_order: 0 },
      { id: 'covered-zone', city_id: 'city', is_active: true, sort_order: 1 },
      { id: 'disabled-zone', city_id: 'city', is_active: false, sort_order: 2 },
    ],
    categories: [
      { id: 'primary-trade', is_active: false, sort_order: 0 },
      { id: 'approved-trade', is_active: true, sort_order: 1 },
      { id: 'unapproved-trade', is_active: true, sort_order: 2 },
    ],
    artisans: [{
      id: 'artisan', slug: 'artisan', public_name: 'Public', bio: 'Presentation', experience_years: 3,
      indicative_pricing: null, whatsapp_phone: '+237690000000', primary_category_id: 'primary-trade', primary_neighborhood_id: 'primary-zone',
      status: 'APPROVED', is_active: true, legal_name: 'PRIVATE', status_reason: 'PRIVATE',
    }],
    artisan_categories: [
      { artisan_id: 'artisan', category_id: 'approved-trade', is_approved: true },
      { artisan_id: 'artisan', category_id: 'unapproved-trade', is_approved: false },
    ],
    artisan_neighborhoods: [
      { artisan_id: 'artisan', neighborhood_id: 'covered-zone' },
      { artisan_id: 'artisan', neighborhood_id: 'disabled-zone' },
    ],
    artisan_verifications: [
      { id: 'v', artisan_id: 'artisan', type: 'IDENTITY', status: 'APPROVED', superseded_at: null, legal_name: 'PRIVATE' },
      { id: 'old', artisan_id: 'artisan', type: 'PROFESSIONAL_DOCUMENT', status: 'APPROVED', superseded_at: '2026-01-01' },
    ],
    subscriptions: [],
    reviews: [
      { id: 'r', artisan_id: 'artisan', rating: 4, status: 'PUBLISHED', original_comment: 'PRIVATE' },
      { id: 'pending', artisan_id: 'artisan', rating: 1, status: 'PENDING' },
    ],
    artisan_media: [
      { id: 'm', artisan_id: 'artisan', bucket: 'approved-media', object_path: 'public.webp', status: 'PUBLISHED', sort_order: 0 },
      { id: 'private', artisan_id: 'artisan', bucket: 'artisan-documents', object_path: 'cni.webp', status: 'PUBLISHED', sort_order: 0 },
      { id: 'pending', artisan_id: 'artisan', bucket: 'approved-media', object_path: 'pending.webp', status: 'PENDING', sort_order: 0 },
    ],
  }
}
describe('directory eligibility and data boundaries', () => {
  it('matches approved secondary trades and covered zones beyond a hidden primary city', async () => {
    const c = database(fixtures())
    const rows = await publicDirectory(c.db, { category: 'approved-trade', neighborhood: 'covered-zone', city: 'city' })
    expect(rows).toHaveLength(1)
    expect(rows[0]).toMatchObject({ category_ids: ['approved-trade'], neighborhood_ids: ['covered-zone'], profile: { identity_checked: true, professional_document_checked: false, sponsored: false, rating_avg: 4, rating_count: 1, photos: ['https://storage.test/approved-media/public.webp'] } })
    expect(JSON.stringify(rows)).not.toContain('PRIVATE')
    expect(c.selections.every(s => !s.fields.includes('*'))).toBe(true)
    expect(c.selections.find(s => s.table === 'artisan_verifications')?.fields).not.toContain('legal_name')
    expect(c.selections.find(s => s.table === 'reviews')?.fields).not.toContain('original_comment')
  })
  it.each([
    { category: 'unapproved-trade' }, { category: 'primary-trade' }, { neighborhood: 'disabled-zone' },
    { city: 'hidden-city' }, { city: 'hidden-city', neighborhood: 'covered-zone' },
  ])('does not match ineligible filter %j', async filters => expect(await publicDirectory(database(fixtures()).db, filters)).toEqual([]))
  it.each(['PENDING', 'REJECTED', 'SUSPENDED', 'ARCHIVED'])('hides %s profiles and contact information', async status => {
    const tables = fixtures(); tables.artisans![0]!.status = status
    expect(await publicDirectory(database(tables).db, { slug: 'artisan' })).toEqual([])
  })
  it('hides inactive profiles even if approved', async () => {
    const tables = fixtures(); tables.artisans![0]!.is_active = false
    expect(await publicDirectory(database(tables).db, {})).toEqual([])
  })
  it('returns no profile when all covered zones close', async () => {
    const tables = fixtures(); tables.neighborhoods![1]!.is_active = false
    expect(await publicDirectory(database(tables).db, {})).toEqual([])
  })
  it('keeps a listed city searchable even when requests are closed', async () => {
    const result = await loadCatalog(database(fixtures()).db)
    expect(result.cities.map(c => c.id)).toEqual(['city'])
    expect(result.neighborhoods.map(n => n.id)).toEqual(['covered-zone'])
    expect((await loadCatalog(database(fixtures()).db, true)).cities).toHaveLength(2)
  })
  it('reads more than one database page instead of relying on the default cap', async () => {
    const rows = Array.from({ length: 1001 }, (_, id) => ({ id: String(id) }))
    expect(await readRows(database({ cities: rows }).db, 'cities', 'id')).toHaveLength(1001)
  })
  it('fails explicitly instead of presenting a truncated directory past pilot capacity', async () => {
    const rows = Array.from({ length: 5001 }, (_, id) => ({ id: String(id) }))
    await expect(readRows(database({ cities: rows }).db, 'cities', 'id')).rejects.toMatchObject({ statusCode: 503 })
  })
})
