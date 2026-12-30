import { createClient, type Session, type SupabaseClient } from '@supabase/supabase-js'

export function useAdminAuth() {
  // Component-scoped client, initialized in the browser only. No server singleton or SSR session.
  const client = shallowRef<SupabaseClient | null>(null)
  const session = shallowRef<Session | null>(null)
  const aal2 = ref(false)
  const config = useRuntimeConfig()
  const configured = Boolean(config.public.supabaseUrl && config.public.supabaseAnonKey)
  let unsubscribe: (() => void) | undefined
  async function updateAssurance() {
    if (!client.value || !session.value) { aal2.value = false; return }
    const { data, error } = await client.value.auth.mfa.getAuthenticatorAssuranceLevel()
    aal2.value = !error && data?.currentLevel === 'aal2'
  }
  onMounted(async () => {
    if (!configured) return
    try {
      client.value = createClient(String(config.public.supabaseUrl), String(config.public.supabaseAnonKey))
      const { data: listener } = client.value.auth.onAuthStateChange((_event, nextSession) => {
        session.value = nextSession
        aal2.value = false
        // Keep async auth calls outside Supabase's synchronous auth-event lock.
        setTimeout(() => { void updateAssurance() }, 0)
      })
      unsubscribe = () => listener.subscription.unsubscribe()
      const { data } = await client.value.auth.getSession()
      session.value = data.session
      await updateAssurance()
    } catch { client.value = null }
  })
  onBeforeUnmount(() => { unsubscribe?.(); client.value?.auth.stopAutoRefresh() })
  async function request<T>(path: string, options: { method?: 'GET' | 'POST' | 'PATCH'; body?: Record<string, unknown> } = {}) {
    if (!client.value) throw new Error('Authentication unavailable')
    const { data, error } = await client.value.auth.getSession()
    if (error || !data.session) throw new Error('Authentication required')
    await updateAssurance()
    if (!aal2.value) throw new Error('MFA required')
    return $fetch<T>(path, { ...options, headers: { Authorization: `Bearer ${data.session.access_token}` }, cache: 'no-store' })
  }
  return { client, session, aal2, configured, updateAssurance, request }
}
