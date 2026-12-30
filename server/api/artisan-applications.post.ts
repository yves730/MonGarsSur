import { createError, defineEventHandler } from 'h3'

export default defineEventHandler(() => {
  // Do not parse or store identity uploads until content processing is available.
  throw createError({ statusCode: 503, statusMessage: 'Artisan registration is disabled until secure image validation, metadata removal and private storage cleanup are deployed. Do not send identity documents.' })
})
