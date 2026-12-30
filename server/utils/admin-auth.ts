import { createError } from 'h3'
import type { Database } from './api'

export async function verifyAdminToken(db: Database, token: string): Promise<string> {
  const user = await db.auth.getUser(token)
  if (user.error || !user.data.user) throw createError({ statusCode: 401, statusMessage: 'Invalid or expired access token.' })
  const claims = await db.auth.getClaims(token)
  const verifiedClaims = claims.data?.claims
  if (claims.error || !verifiedClaims || verifiedClaims.sub !== user.data.user.id || verifiedClaims.aal !== 'aal2') throw createError({ statusCode: 403, statusMessage: 'Verified MFA (aal2) required.' })
  const membership = await db.from('admin_memberships').select('user_id,role,is_active').eq('user_id', user.data.user.id).eq('is_active', true).maybeSingle()
  if (membership.error) throw createError({ statusCode: 503, statusMessage: 'Administrator membership lookup unavailable.' })
  if (!membership.data || !membership.data.is_active || !['OWNER', 'ADMIN'].includes(membership.data.role)) throw createError({ statusCode: 403, statusMessage: 'Active administrator membership required.' })
  return user.data.user.id
}
