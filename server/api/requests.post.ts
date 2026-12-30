import { createError, defineEventHandler, setResponseStatus } from 'h3'
import { requestSchema } from '../../shared/validation'
import { dbError, jsonBody, rateLimit, requireSameOrigin, serviceClient, validate } from '../utils/api'

export default defineEventHandler(async event => {
  requireSameOrigin(event); rateLimit(event, 'requests', 5)
  const body = validate(requestSchema, await jsonBody(event))
  const db = serviceClient(event)
  // RPC repeats catalog checks transactionally and returns only a non-authorizing reference.
  const result = await db.rpc('create_public_request', {
    p_client_name: body.client_name, p_client_whatsapp: body.client_whatsapp,
    p_category_id: body.category_id, p_neighborhood_id: body.neighborhood_id, p_description: body.description,
  })
  dbError(result.error)
  if (!result.data || typeof result.data.reference !== 'string') throw createError({ statusCode: 503, statusMessage: 'Request RPC returned an invalid reference. Check migration compatibility.' })
  setResponseStatus(event, 201)
  return { data: { reference: result.data.reference } }
})
