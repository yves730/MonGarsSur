import { defineEventHandler } from 'h3'
import { serviceClient } from '../utils/api'
import { loadCatalog } from '../utils/directory'

export default defineEventHandler(async event => ({ data: await loadCatalog(serviceClient(event)) }))
