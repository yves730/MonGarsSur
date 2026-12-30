import { createError, defineEventHandler, getRouterParam } from 'h3'
import { z } from 'zod'
import { dbError, serviceClient, validate } from '../../utils/api'
import { publicDirectory } from '../../utils/directory'

export default defineEventHandler(async event => {
  const slug = validate(z.string().regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/).max(100), getRouterParam(event, 'slug'))
  const db = serviceClient(event)
  const artisan = (await publicDirectory(db, { slug }))[0]
  if (!artisan) throw createError({ statusCode: 404, statusMessage: 'Artisan not available.' })
  const reviews = await db.from('reviews').select('display_name,rating,published_comment,created_at').eq('artisan_id', artisan.profile.id).eq('status', 'PUBLISHED').order('created_at', { ascending: false }).order('id').limit(50)
  dbError(reviews.error)
  return { data: { ...artisan.profile, category_ids: artisan.category_ids, neighborhood_ids: artisan.neighborhood_ids, reviews: reviews.data || [] } }
})
