import { describe, expect, it } from 'vitest'
import { badgeEligibility, mapPublicProfile, type PaidSubscription, type Verification } from '../../shared/public-profile'

const now = Date.parse('2026-12-29T12:00:00Z')
const verification: Verification = { artisan_id: 'a', type: 'IDENTITY', status: 'APPROVED', superseded_at: null }
const subscription: PaidSubscription = { artisan_id: 'a', starts_at: '2026-12-01T00:00:00Z', ends_at: '2027-01-01T00:00:00Z', cancelled_at: null, payment: { artisan_id: 'a', status: 'CONFIRMED' } }

describe('derived public badges', () => {
  it('defaults to false', () => expect(badgeEligibility('a', [], [], now)).toEqual({ identity_checked: false, professional_document_checked: false, sponsored: false }))
  it('separates identity and professional controls', () => {
    expect(badgeEligibility('a', [verification], [], now)).toMatchObject({ identity_checked: true, professional_document_checked: false })
    expect(badgeEligibility('a', [{ ...verification, type: 'PROFESSIONAL_DOCUMENT' }], [], now)).toMatchObject({ identity_checked: false, professional_document_checked: true })
  })
  it('ignores superseded, revoked, pending and other artisan checks', () => {
    for (const invalid of [{ superseded_at: '2026-01-01' }, { status: 'REVOKED' }, { status: 'PENDING' }, { artisan_id: 'b' }]) expect(badgeEligibility('a', [{ ...verification, ...invalid }], [], now).identity_checked).toBe(false)
  })
  it('requires current paid confirmed matching subscription', () => {
    expect(badgeEligibility('a', [], [subscription], now).sponsored).toBe(true)
    for (const invalid of [
      { cancelled_at: '2026-12-28' }, { starts_at: '2027-01-01' }, { ends_at: '2026-12-29T12:00:00Z' },
      { payment: null }, { payment: { artisan_id: 'b', status: 'CONFIRMED' } },
      { payment: { artisan_id: 'a', status: 'REFUNDED' } }, { payment: { artisan_id: 'a', status: 'PENDING' } },
    ]) expect(badgeEligibility('a', [], [{ ...subscription, ...invalid }], now).sponsored).toBe(false)
  })
})
describe('public field allowlist', () => {
  const row = { id: 'a', slug: 'artisan', public_name: 'Public', bio: null, experience_years: 2, indicative_pricing: null, primary_category_id: 'c', primary_neighborhood_id: 'n', whatsapp_phone: '+237690000000', legal_name: 'PRIVATE', object_path: 'PRIVATE', token: 'PRIVATE', status: 'APPROVED' }
  it('does not spread private fields', () => {
    const result = mapPublicProfile(row, badgeEligibility('a', [], []), [], [])
    expect(result).not.toHaveProperty('legal_name')
    expect(result).not.toHaveProperty('object_path')
    expect(result).not.toHaveProperty('token')
    expect(result).not.toHaveProperty('status')
    expect(result.rating_avg).toBeNull()
    expect(result.rating_count).toBe(0)
  })
  it('counts only published ratings', () => {
    const result = mapPublicProfile(row, badgeEligibility('a', [], []), [{ rating: 5, status: 'PUBLISHED' }, { rating: 3, status: 'PUBLISHED' }, { rating: 1, status: 'PENDING' }], ['https://example.test/public.webp'])
    expect(result.rating_avg).toBe(4)
    expect(result.rating_count).toBe(2)
  })
})
