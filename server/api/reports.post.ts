import { createError, defineEventHandler, setResponseStatus } from 'h3'
import { reportSchema } from '../../shared/validation'
import { dbError, jsonBody, rateLimit, requireSameOrigin, serviceClient, validate } from '../utils/api'

export default defineEventHandler(async event => {
  requireSameOrigin(event); rateLimit(event, 'reports', 5)
  const body = validate(reportSchema, await jsonBody(event))
  const db = serviceClient(event)
  const target = await db.from('artisans').select('id').eq('id', body.artisan_id).eq('status', 'APPROVED').eq('is_active', true).maybeSingle()
  dbError(target.error)
  if (!target.data) throw createError({ statusCode: 404, statusMessage: 'Artisan not available for this reporting channel.' })
  const result = await db.from('reports').insert({ ...body, subject_type: 'ARTISAN', status: 'NEW' })
  dbError(result.error)
  setResponseStatus(event, 201)
  return { data: { received: true } }
})
