import { loadEnvFile } from 'node:process'

try {
  loadEnvFile('.env')
} catch (error) {
  if (error.code !== 'ENOENT') throw error
}

// Ne pas exposer le serveur de développement au réseau local par défaut.
process.env.NITRO_HOST = '127.0.0.1'
process.env.NITRO_PORT = process.env.PORT || '3000'
await import('../.output/server/index.mjs')
