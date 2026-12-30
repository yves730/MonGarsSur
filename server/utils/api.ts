import { createClient } from '@supabase/supabase-js'
import { createError, getHeader, setHeader, type H3Event } from 'h3'
import { useRuntimeConfig } from '#imports'
import type { z } from 'zod'
import { verifyAdminToken } from './admin-auth'

export function serviceClient(event: H3Event) {
  const config = useRuntimeConfig(event)
  if (!config.supabaseUrl || !config.supabaseServiceRoleKey) throw createError({ statusCode: 503, statusMessage: 'Configure NUXT_SUPABASE_URL and NUXT_SUPABASE_SERVICE_ROLE_KEY on the server.' })
  return createClient(config.supabaseUrl, config.supabaseServiceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  })
}
export type Database = ReturnType<typeof serviceClient>
export function dbError(error: { code?: string } | null) {
  if (!error) return
  if (error.code === '23505') throw createError({ statusCode: 409, statusMessage: 'This record already exists.' })
  if (['23503', '23514', '22023', 'P0001'].includes(error.code || '')) throw createError({ statusCode: 400, statusMessage: 'Invalid or unavailable selection, or invitation already used/expired.' })
  throw createError({ statusCode: 503, statusMessage: 'Database operation unavailable. Check migrations and server connectivity.' })
}
export function validate<T>(schema: z.ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input)
  if (!result.success) throw createError({ statusCode: 400, statusMessage: 'Invalid input.', data: { issues: result.error.issues.map(i => ({ path: i.path.join('.'), message: i.message })) } })
  return result.data
}

// Socket peers only: forwarded headers are not authenticated client identities.
const windows = new Map<string, { count: number; until: number }>()
export function rateLimit(event: H3Event, scope: string, limit = 10) {
  const now = Date.now()
  for (const [key, value] of windows) if (value.until <= now) windows.delete(key)
  const key = `${scope}:${event.node.req.socket?.remoteAddress || 'unknown'}`
  let entry = windows.get(key)
  if (!entry) {
    if (windows.size >= 10000) throw createError({ statusCode: 503, statusMessage: 'Pilot rate limiter at capacity. Retry later.' })
    entry = { count: 0, until: now + 60000 }; windows.set(key, entry)
  }
  entry.count++
  setHeader(event, 'X-RateLimit-Limit', limit)
  setHeader(event, 'X-RateLimit-Remaining', Math.max(0, limit - entry.count))
  setHeader(event, 'X-RateLimit-Scope', 'process-local-socket-peer')
  if (entry.count > limit) {
    setHeader(event, 'Retry-After', Math.ceil((entry.until - now) / 1000))
    throw createError({ statusCode: 429, statusMessage: 'Too many submissions. Retry later.' })
  }
}
export function requireSameOrigin(event: H3Event) {
  const origin = getHeader(event, 'origin')
  const configured = useRuntimeConfig(event).public.siteUrl
  let expected: string
  try { expected = new URL(configured).origin }
  catch { throw createError({ statusCode: 503, statusMessage: 'Configure NUXT_PUBLIC_SITE_URL with the canonical site origin.' }) }
  if (!origin || origin !== expected || getHeader(event, 'sec-fetch-site') === 'cross-site') {
    throw createError({ statusCode: 403, statusMessage: 'Submit from the configured site origin.' })
  }
}
export async function jsonBody(event: H3Event): Promise<unknown> {
  if (getHeader(event, 'content-type')?.split(';')[0]?.trim().toLowerCase() !== 'application/json') throw createError({ statusCode: 415, statusMessage: 'Use application/json.' })
  const max = 16384
  const length = getHeader(event, 'content-length')
  if (length && (!/^\d+$/.test(length) || Number(length) > max)) throw createError({ statusCode: 413, statusMessage: 'JSON body exceeds 16 KiB.' })
  // Count actual bytes too, including chunked bodies, without retaining excess data.
  const raw = await new Promise<string>((resolve, reject) => {
    const chunks: Buffer[] = []; let size = 0; let exceeded = false
    event.node.req.on('data', (chunk: Buffer) => {
      size += chunk.length
      if (size > max) {
        if (!exceeded) reject(createError({ statusCode: 413, statusMessage: 'JSON body exceeds 16 KiB.' }))
        exceeded = true; chunks.length = 0
      } else if (!exceeded) chunks.push(chunk)
    })
    event.node.req.on('end', () => { if (!exceeded) resolve(Buffer.concat(chunks).toString('utf8')) })
    event.node.req.on('error', () => reject(createError({ statusCode: 400, statusMessage: 'Incomplete request body.' })))
    event.node.req.on('aborted', () => reject(createError({ statusCode: 400, statusMessage: 'Incomplete request body.' })))
  })
  try { return JSON.parse(raw) }
  catch { throw createError({ statusCode: 400, statusMessage: 'Invalid JSON.' }) }
}
export async function requireAdmin(event: H3Event) {
  const authorization = getHeader(event, 'authorization')
  const match = /^Bearer ([^\s]+)$/i.exec(authorization || '')
  if (!match) throw createError({ statusCode: 401, statusMessage: 'Bearer access token required.' })
  const db = serviceClient(event)
  const token = match[1]!
  return { db, userId: await verifyAdminToken(db, token) }
}
