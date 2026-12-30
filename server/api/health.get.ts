import { defineEventHandler } from 'h3'
import { useRuntimeConfig } from '#imports'

export default defineEventHandler((event) => {
  const config = useRuntimeConfig(event)
  return { data: { status: 'ok', configured: Boolean(config.supabaseUrl && config.supabaseServiceRoleKey) } }
})
