import { createHash } from 'node:crypto'
import { defineEventHandler, setResponseStatus } from 'h3'
import { reviewSchema } from '../../shared/validation'
import { dbError, jsonBody, rateLimit, requireSameOrigin, serviceClient, validate } from '../utils/api'

export default defineEventHandler(async event => {
  requireSameOrigin(event); rateLimit(event, 'reviews', 10)
  const body = validate(reviewSchema, await jsonBody(event))
  const result = await serviceClient(event).rpc('submit_review', {
    p_token_hash: createHash('sha256').update(body.token, 'utf8').digest('hex'),
    p_rating: body.rating, p_display_name: body.display_name, p_comment: body.comment,
  })
  dbError(result.error)
  setResponseStatus(event, 201)
  return { data: { received: true } }
})
