import tailwindcss from '@tailwindcss/vite'

export default defineNuxtConfig({
  compatibilityDate: '2026-12-01',
  devtools: { enabled: false },
  css: ['~/assets/css/main.css'],
  vite: { plugins: [tailwindcss()] },
  runtimeConfig: {
    supabaseUrl: '',
    supabaseServiceRoleKey: '',
    public: { supabaseUrl: '', supabaseAnonKey: '', siteUrl: 'http://localhost:3000' },
  },
  app: {
    head: {
      htmlAttrs: { lang: 'fr' },
      title: 'MonGarsSur | Les bons artisans, pres de chez vous',
      meta: [{ name: 'description', content: 'Trouvez un artisan au Cameroun. Identite controlee, contact WhatsApp et accompagnement humain.' }],
    },
  },
  routeRules: {
    '/admin/**': { headers: { 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex, nofollow' } },
    '/api/**': { headers: { 'Cache-Control': 'no-store' } },
  },
  nitro: {
    routeRules: { '/**': { headers: { 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'same-origin', 'Permissions-Policy': 'camera=(), microphone=(), geolocation=()' } } },
  },
})
