import { describe, expect, it, vi } from 'vitest'
import { verifyAdminToken } from '../../server/utils/admin-auth'
import type { Database } from '../../server/utils/api'

function client(options: { userError?: boolean; claimsError?: boolean; aal?: string; sub?: string; member?: boolean; role?: string; active?: boolean; dbError?: boolean } = {}) {
  const calls: string[] = []
  const query = {
    select: vi.fn().mockReturnThis(), eq: vi.fn().mockReturnThis(),
    maybeSingle: vi.fn(async () => ({
      data: options.member === false ? null : { user_id: 'admin-user', role: options.role || 'ADMIN', is_active: options.active !== false },
      error: options.dbError ? { message: 'PRIVATE DATABASE DETAIL' } : null,
    })),
  }
  const db = {
    auth: {
      getUser: vi.fn(async (token: string) => { calls.push(`getUser:${token}`); return { data: { user: options.userError ? null : { id: 'admin-user', user_metadata: { role: 'OWNER', aal: 'aal2' } } }, error: options.userError ? new Error('bad token') : null } }),
      getClaims: vi.fn(async (token: string) => { calls.push(`getClaims:${token}`); return { data: { claims: { sub: options.sub || 'admin-user', aal: options.aal || 'aal2' } }, error: options.claimsError ? new Error('bad signature') : null } }),
    },
    from: vi.fn().mockReturnValue(query),
  }
  return { db: db as unknown as Database, raw: db, query, calls }
}
describe('admin authorization', () => {
  it('validates user then claims then active membership', async () => {
    const c = client()
    expect(await verifyAdminToken(c.db, 'test-token')).toBe('admin-user')
    expect(c.calls).toEqual(['getUser:test-token', 'getClaims:test-token'])
    expect(c.raw.from).toHaveBeenCalledWith('admin_memberships')
    expect(c.query.eq).toHaveBeenCalledWith('user_id', 'admin-user')
    expect(c.query.eq).toHaveBeenCalledWith('is_active', true)
  })
  it('does not use claims or memberships for invalid getUser tokens', async () => {
    const c = client({ userError: true })
    await expect(verifyAdminToken(c.db, 'invalid')).rejects.toMatchObject({ statusCode: 401 })
    expect(c.raw.auth.getClaims).not.toHaveBeenCalled()
    expect(c.raw.from).not.toHaveBeenCalled()
  })
  it.each([{ aal: 'aal1' }, { claimsError: true }, { sub: 'different-user' }])('rejects insufficient/unverified claims %j', async options => {
    const c = client(options)
    await expect(verifyAdminToken(c.db, 'token')).rejects.toMatchObject({ statusCode: 403 })
    expect(c.raw.from).not.toHaveBeenCalled()
  })
  it.each([{ member: false }, { active: false }, { role: 'USER' }])('rejects membership %j despite privileged user metadata', async options => {
    await expect(verifyAdminToken(client(options).db, 'token')).rejects.toMatchObject({ statusCode: 403 })
  })
  it('fails closed without exposing membership database errors', async () => {
    await expect(verifyAdminToken(client({ dbError: true }).db, 'token')).rejects.toMatchObject({ statusCode: 503, statusMessage: 'Administrator membership lookup unavailable.' })
  })
})
