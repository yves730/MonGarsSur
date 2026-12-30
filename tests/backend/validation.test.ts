import { describe, expect, it } from 'vitest'
import { catalogSchemas, directoryQuerySchema, normalizePhone, reportSchema, requestSchema, reviewSchema } from '../../shared/validation'

const category_id = '10000000-0000-4000-8000-000000000001'
const neighborhood_id = '10000000-0000-4000-8000-000000000002'
const request = { client_name: 'Client', client_whatsapp: '690 000 000', category_id, neighborhood_id, description: 'Une fuite dans la cuisine.' }

describe('phone normalization', () => {
  it.each([
    ['690 000 000', '+237690000000'], ['+237 (690) 000-000', '+237690000000'],
    ['00237 690000000', '+237690000000'], ['+33 6 12 34 56 78', '+33612345678'],
    ['222000000', '+237222000000'],
  ])('normalizes %s', (input, expected) => expect(normalizePhone(input)).toBe(expected))
  it.each(['', '69000000', '237690000000', '+000000000', '+1234567890123456', '+237<script>', '+237/690000000'])('rejects %s', input => expect(() => normalizePhone(input)).toThrow())
})
describe('strict public input', () => {
  it('normalizes the phone and trims text', () => expect(requestSchema.parse({ ...request, client_name: ' Client ' })).toMatchObject({ client_name: 'Client', client_whatsapp: '+237690000000' }))
  it.each(['status', 'is_active', 'identity_checked', 'photo', 'source', 'assigned_artisan_id'])('rejects injected field %s', key => expect(requestSchema.safeParse({ ...request, [key]: 'APPROVED' }).success).toBe(false))
  it('rejects short descriptions and invalid IDs', () => {
    expect(requestSchema.safeParse({ ...request, description: 'short' }).success).toBe(false)
    expect(requestSchema.safeParse({ ...request, category_id: 'bad' }).success).toBe(false)
  })
  it('accepts reports but not automatic suspension flags', () => {
    const report = { artisan_id: category_id, reporter_contact: '+237690000000', reason: 'Contact', description: 'Un signalement a examiner.' }
    expect(reportSchema.safeParse(report).success).toBe(true)
    expect(reportSchema.safeParse({ ...report, reporter_contact: 'client@example.test' }).success).toBe(true)
    expect(reportSchema.safeParse({ ...report, reporter_contact: 'not a contact' }).success).toBe(false)
    expect(reportSchema.safeParse({ ...report, suspend: true }).success).toBe(false)
  })
  it('requires invitation and integer rating', () => {
    const review = { token: 'a'.repeat(64), rating: 4, display_name: 'Client', comment: '' }
    expect(reviewSchema.safeParse(review).success).toBe(true)
    for (const rating of [0, 6, 3.5, '5']) expect(reviewSchema.safeParse({ ...review, rating }).success).toBe(false)
    expect(reviewSchema.safeParse({ ...review, token: '' }).success).toBe(false)
    expect(reviewSchema.safeParse({ ...review, status: 'PUBLISHED' }).success).toBe(false)
  })
  it('bounds and defaults pagination', () => {
    expect(directoryQuerySchema.parse({})).toMatchObject({ page: 1, pageSize: 12 })
    for (const page of ['0', '-1', 'x', ['1', '2']]) expect(directoryQuerySchema.safeParse({ page }).success).toBe(false)
    expect(directoryQuerySchema.safeParse({ pageSize: 51 }).success).toBe(false)
  })
  it('forbids catalog privilege fields and city relocation', () => {
    expect(catalogSchemas.cities.safeParse({ name: 'Douala', slug: 'douala', is_listed: true, accepts_requests: false, admin: true }).success).toBe(false)
    expect(catalogSchemas.neighborhoods.omit({ city_id: true }).partial().safeParse({ city_id: category_id }).success).toBe(false)
  })
})
