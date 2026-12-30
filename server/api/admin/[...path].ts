import { createError, defineEventHandler, getQuery, getRouterParam, setResponseStatus } from 'h3'
import { z } from 'zod'
import { catalogSchemas, paginationSchema, uuidSchema } from '../../../shared/validation'
import { dbError, jsonBody, rateLimit, requireAdmin, validate } from '../../utils/api'
import { artisanFields, catalogFields, loadCatalog, publicDirectory } from '../../utils/directory'

export default defineEventHandler(async event => {
  const { db, userId } = await requireAdmin(event)
  const path = (getRouterParam(event, 'path') || '').split('/').filter(Boolean)
  const method = event.method
  rateLimit(event, `admin:${userId}`, 120)
  if (method === 'GET' && path.length === 1 && path[0] === 'dashboard') {
    const [artisans, requests, reports] = await Promise.all([
      publicDirectory(db, {}),
      db.from('requests').select('id', { count: 'exact', head: true }),
      db.from('reports').select('id', { count: 'exact', head: true }),
    ])
    dbError(requests.error); dbError(reports.error)
    return { data: { artisans: artisans.length, requests: requests.count || 0, reports: reports.count || 0 } }
  }
  if (method === 'GET' && path.length === 1 && ['artisans', 'requests', 'reports'].includes(path[0]!)) {
    const query = validate(paginationSchema, getQuery(event))
    const fields = {
      artisans: `${artisanFields},status,is_active,created_at`,
      requests: 'id,public_reference,client_name,client_whatsapp,category_id,neighborhood_id,description,status,source,assigned_artisan_id,assigned_at,completed_at,client_confirmed_at,confirmation_method,created_at',
      reports: 'id,artisan_id,request_id,reporter_contact,subject_type,reason,description,severity,status,assigned_admin_id,decision,resolved_at,created_at',
    }
    const kind = path[0] as keyof typeof fields
    const start = (query.page - 1) * query.pageSize
    const result = await db.from(kind).select(fields[kind], { count: 'exact' }).order('created_at', { ascending: false }).order('id').range(start, start + query.pageSize - 1)
    dbError(result.error)
    return { data: result.data || [], total: result.count || 0, ...query }
  }
  if (method === 'GET' && path.length === 1 && path[0] === 'catalog') return { data: await loadCatalog(db, true) }
  if (path[0] === 'catalog' && (method === 'POST' && path.length === 2 || method === 'PATCH' && path.length === 3)) {
    const kind = validate(z.enum(['cities', 'neighborhoods', 'categories']), path[1])
    const schema = catalogSchemas[kind]
    const input = await jsonBody(event)
    // city_id cannot be patched: geographic history must not be relocated.
    const patchSchemas = {
      cities: catalogSchemas.cities.partial(),
      neighborhoods: catalogSchemas.neighborhoods.omit({ city_id: true }).partial(),
      categories: catalogSchemas.categories.partial(),
    }
    const body = method === 'POST' ? validate<Record<string, unknown>>(schema, input) : validate<Record<string, unknown>>(patchSchemas[kind], input)
    if (!Object.keys(body).length) throw createError({ statusCode: 400, statusMessage: 'At least one configurable field is required.' })
    const id = method === 'PATCH' ? validate(uuidSchema, path[2]) : undefined
    const audit = await db.from('audit_logs').insert({ actor_id: userId, action: method === 'POST' ? 'CATALOG_CREATE_ATTEMPT' : 'CATALOG_UPDATE_ATTEMPT', target_type: kind, target_id: id || null })
    dbError(audit.error)
    const result = method === 'POST'
      ? await db.from(kind).insert(body).select(catalogFields[kind]).single()
      : await db.from(kind).update(body).eq('id', id!).select(catalogFields[kind]).maybeSingle()
    dbError(result.error)
    if (!result.data) throw createError({ statusCode: 404, statusMessage: 'Catalog entry not found.' })
    if (method === 'POST') setResponseStatus(event, 201)
    return { data: result.data }
  }
  if (method === 'POST' && path.length === 3 && path[0] === 'documents' && path[2] === 'url') {
    const id = validate(uuidSchema, path[1])
    const body = await jsonBody(event)
    validate(z.strictObject({}), body)
    const document = await db.from('artisan_documents').select('id,bucket,object_path,deleted_at,delete_after').eq('id', id).is('deleted_at', null).maybeSingle()
    dbError(document.error)
    if (!document.data || (document.data.delete_after && Date.parse(document.data.delete_after) <= Date.now())) throw createError({ statusCode: 404, statusMessage: 'Document unavailable or retention period expired.' })
    if (document.data.bucket !== 'artisan-documents') throw createError({ statusCode: 503, statusMessage: 'Document is not in the authorized private document bucket.' })
    // Log access authorization before issuing a bearer URL; never log the path or URL.
    const audit = await db.from('audit_logs').insert({ actor_id: userId, action: 'DOCUMENT_URL_AUTHORIZED', target_type: 'artisan_documents', target_id: id })
    dbError(audit.error)
    const result = await db.storage.from(document.data.bucket).createSignedUrl(document.data.object_path, 60)
    if (result.error || !result.data?.signedUrl) throw createError({ statusCode: 503, statusMessage: 'Private storage unavailable.' })
    return { data: { url: result.data.signedUrl, expiresIn: 60 } }
  }
  throw createError({ statusCode: 404, statusMessage: 'Admin operation not implemented.' })
})
