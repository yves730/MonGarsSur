import { defineEventHandler, getQuery } from 'h3'
import { directoryQuerySchema } from '../../../shared/validation'
import { serviceClient, validate } from '../../utils/api'
import { publicDirectory } from '../../utils/directory'

export default defineEventHandler(async event => {
  const query = validate(directoryQuerySchema, getQuery(event))
  const rows = await publicDirectory(serviceClient(event), query)
  const start = (query.page - 1) * query.pageSize
  return { data: rows.slice(start, start + query.pageSize).map(a => a.profile), total: rows.length, page: query.page, pageSize: query.pageSize }
})
