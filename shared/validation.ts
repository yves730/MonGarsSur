import { z } from 'zod'

export function normalizePhone(input: string): string {
  const compact = input.trim().replace(/[\s().-]/g, '')
  const international = compact.startsWith('00') ? `+${compact.slice(2)}` : compact
  const phone = /^[26]\d{8}$/.test(international) ? `+237${international}` : international
  if (!/^\+[1-9]\d{7,14}$/.test(phone)) throw new Error('Use an international phone number, e.g. +237690000000.')
  return phone
}

const text = (min: number, max: number) => z.string().trim().min(min).max(max)
export const uuidSchema = z.uuid()
export const phoneSchema = text(8, 40).transform((value, ctx) => {
  try { return normalizePhone(value) }
  catch { ctx.addIssue({ code: 'custom', message: 'Invalid international phone number.' }); return z.NEVER }
})
export const requestSchema = z.strictObject({
  client_name: text(2, 100), client_whatsapp: phoneSchema,
  category_id: uuidSchema, neighborhood_id: uuidSchema, description: text(10, 2000),
})
export const reportSchema = z.strictObject({
  artisan_id: uuidSchema, reporter_contact: z.union([phoneSchema, z.email().trim().max(200)]), reason: text(3, 100), description: text(10, 2000),
})
export const reviewSchema = z.strictObject({
  token: text(32, 512).regex(/^[A-Za-z0-9_-]+$/), rating: z.number().int().min(1).max(5),
  display_name: text(2, 100), comment: text(0, 2000),
})
export const directoryQuerySchema = z.strictObject({
  city: uuidSchema.optional(), neighborhood: uuidSchema.optional(), category: uuidSchema.optional(),
  page: z.coerce.number().int().min(1).max(10000).default(1),
  pageSize: z.coerce.number().int().min(1).max(50).default(12),
})
export const paginationSchema = z.strictObject({
  page: z.coerce.number().int().min(1).max(10000).default(1),
  pageSize: z.coerce.number().int().min(1).max(50).default(25),
})
const slug = text(1, 100).regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/)
const order = z.number().int().min(0).max(100000)
export const catalogSchemas = {
  cities: z.strictObject({ name: text(2, 100), slug, is_listed: z.boolean(), accepts_requests: z.boolean(), sort_order: order.default(0) }),
  neighborhoods: z.strictObject({ city_id: uuidSchema, name: text(2, 100), slug, is_active: z.boolean(), sort_order: order.default(0) }),
  categories: z.strictObject({ label: text(2, 100), slug, icon: z.enum(['wrench', 'zap', 'droplets', 'hammer', 'paintbrush', 'fan', 'key', 'building']).nullable().optional(), is_active: z.boolean(), sort_order: order.default(0) }),
}
