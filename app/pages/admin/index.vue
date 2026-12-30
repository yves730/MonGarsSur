<script setup lang="ts">
import type { Catalog } from '~/types/api'
useSeoMeta({ title: 'Administration · MonGarsSûr', robots: 'noindex, nofollow' })
const { client, session, aal2, configured, updateAssurance, request } = useAdminAuth()
const email = ref(''); const password = ref(''); const code = ref('')
const busy = ref(false); const error = ref(''); const message = ref('')
const qr = ref(''); const secret = ref(''); const factorId = ref('')
const dashboard = ref<{ artisans: number; requests: number; reports: number } | null>(null)
const catalog = ref<Catalog | null>(null)
const loading = ref(false)
const kind = ref<'cities' | 'neighborhoods' | 'categories'>('cities')
const editId = ref(''); const label = ref(''); const slug = ref(''); const cityId = ref('')
const listed = ref(true); const accepts = ref(true); const active = ref(true)
const rows = computed(() => catalog.value?.[kind.value] || [])
const slugValid = computed(() => /^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(slug.value))
let authGeneration = 0
watch([session, aal2], () => {
  authGeneration++
  if (!session.value || !aal2.value) { dashboard.value = null; catalog.value = null }
})
watch(kind, resetEditor)
async function run(action: () => Promise<void>) {
  if (busy.value) return
  busy.value = true; error.value = ''; message.value = ''
  try { await action() } catch (e) { error.value = apiMessage(e) }
  finally { busy.value = false }
}
async function login() {
  await run(async () => {
    if (!client.value) throw new Error('Missing client')
    const { error: authError } = await client.value.auth.signInWithPassword({ email: email.value, password: password.value })
    password.value = ''
    if (authError) { error.value = 'Connexion refusée. Vérifiez vos identifiants ou réessayez plus tard.'; return }
    await updateAssurance()
    message.value = 'Connexion établie. Une double authentification est requise pour accéder aux données.'
  })
}
async function prepareMfa() {
  await run(async () => {
    if (!client.value) throw new Error('Missing client')
    const { data: factors, error: factorError } = await client.value.auth.mfa.listFactors()
    if (factorError) throw factorError
    const existing = factors.totp.find(f => f.status === 'verified')
    if (existing) { factorId.value = existing.id; message.value = 'Saisissez le code de votre application d’authentification.'; return }
    const { data, error: enrollError } = await client.value.auth.mfa.enroll({ factorType: 'totp', friendlyName: `MonGarsSur-${Date.now()}` })
    if (enrollError) throw enrollError
    factorId.value = data.id
    // Supabase supplies SVG QR markup. Encode it as an image, never inject HTML into the DOM.
    const svg = data.totp.qr_code
    qr.value = svg.startsWith('data:image/') ? svg : `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`
    secret.value = data.totp.secret
    message.value = 'Ajoutez ce compte à votre application, puis confirmez un premier code.'
  })
}
async function verifyMfa() {
  await run(async () => {
    if (!client.value || !factorId.value) throw new Error('Missing factor')
    const { data, error: challengeError } = await client.value.auth.mfa.challenge({ factorId: factorId.value })
    if (challengeError) throw challengeError
    const { error: verifyError } = await client.value.auth.mfa.verify({ factorId: factorId.value, challengeId: data.id, code: code.value })
    code.value = ''
    if (verifyError) { error.value = 'Code refusé ou expiré. Utilisez le code actuel de votre application.'; return }
    qr.value = ''; secret.value = ''; factorId.value = ''
    await updateAssurance()
    message.value = 'Double authentification validée. Le serveur vérifiera aussi vos droits administrateur.'
  })
}
async function logout() {
  await run(async () => {
    const result = await client.value?.auth.signOut({ scope: 'local' })
    if (result?.error) throw result.error
    session.value = null; aal2.value = false; qr.value = ''; secret.value = ''; factorId.value = ''; code.value = ''
    dashboard.value = null; catalog.value = null; resetEditor()
  })
}
async function load() {
  if (loading.value) return
  const generation = authGeneration
  loading.value = true; error.value = ''
  try {
    const [d, c] = await Promise.all([request<{ data: { artisans: number; requests: number; reports: number } }>('/api/admin/dashboard'), request<{ data: Catalog }>('/api/admin/catalog')])
    if (generation === authGeneration && aal2.value && session.value) { dashboard.value = d.data; catalog.value = c.data }
  } catch (e) { dashboard.value = null; catalog.value = null; error.value = apiMessage(e) }
  finally { loading.value = false }
}
function resetEditor() { editId.value = ''; label.value = ''; slug.value = ''; cityId.value = ''; listed.value = true; accepts.value = true; active.value = true }
function edit(row: Record<string, unknown>) {
  editId.value = String(row.id); label.value = String(row.name || row.label || ''); slug.value = String(row.slug)
  cityId.value = String(row.city_id || ''); listed.value = row.is_listed === true; accepts.value = row.accepts_requests === true; active.value = row.is_active === true
}
async function save() {
  if (!slugValid.value) return
  const deactivating = kind.value === 'cities' ? !listed.value || !accepts.value : !active.value
  if (editId.value && deactivating && !window.confirm('Cette désactivation peut retirer des profils ou fermer les nouvelles demandes dans la zone ou le métier. Les historiques sont conservés. Confirmer ?')) return
  await run(async () => {
    const body: Record<string, unknown> = { slug: slug.value }
    if (kind.value === 'categories') { body.label = label.value; body.is_active = active.value }
    else { body.name = label.value; if (kind.value === 'cities') { body.is_listed = listed.value; body.accepts_requests = accepts.value } else { body.is_active = active.value; if (!editId.value) body.city_id = cityId.value } }
    await request(`/api/admin/catalog/${kind.value}${editId.value ? `/${encodeURIComponent(editId.value)}` : ''}`, { method: editId.value ? 'PATCH' : 'POST', body })
    resetEditor(); message.value = 'Référentiel enregistré. Les formulaires publics devront être actualisés.'
    await load()
  })
}
</script>
<template>
  <section class="shell section admin-page"><div class="section-heading"><div><p class="eyebrow">Espace réservé</p><h1 class="page-title">L’atelier<br><em>d’administration.</em></h1></div><button v-if="session" class="button button-outline" :disabled="busy" @click="logout">Se déconnecter</button></div>
    <ClientOnly><div v-if="!configured" class="notice"><h2>Authentification non configurée</h2><p>Renseigner les variables publiques <code>NUXT_PUBLIC_SUPABASE_URL</code> et <code>NUXT_PUBLIC_SUPABASE_ANON_KEY</code> dans l’environnement. Aucune clé privilégiée ne doit être exposée dans le navigateur.</p></div>
    <form v-else-if="!session" class="form-card admin-login" @submit.prevent="login"><AppIcon name="lock" :size="32" /><h2>Connexion nominative</h2><p>Un compte connecté ne suffit pas : une MFA et une habilitation administrateur active sont requises.</p><label>Adresse e-mail<input v-model="email" type="email" required autocomplete="username" maxlength="254"></label><label>Mot de passe<input v-model="password" type="password" required autocomplete="current-password"></label><button class="button" :disabled="busy || !client">{{ busy ? 'Connexion…' : 'Se connecter' }}<AppIcon name="arrow" :size="19" /></button><p class="fine-print">La session est persistée par Supabase Auth dans ce navigateur. Utilisez un poste privé et déconnectez-vous après usage.</p></form>
    <div v-else-if="!aal2" class="form-card admin-login"><AppIcon name="lock" :size="32" /><h2>Double authentification</h2><p>Compte connecté : {{ session.user.email }}. Aucune donnée administrative n’est chargée à ce stade.</p><button v-if="!factorId" class="button" :disabled="busy" @click="prepareMfa">Configurer ou utiliser mon application</button><template v-else><img v-if="qr" :src="qr" alt="QR code d’enrôlement de votre authentification à deux facteurs" class="mfa-qr" width="220" height="220"><details v-if="secret"><summary>Configuration manuelle si le QR ne fonctionne pas</summary><code class="mfa-secret">{{ secret }}</code><p class="fine-print">Secret de votre facteur : ne le partagez pas.</p></details><form class="public-form" @submit.prevent="verifyMfa"><label>Code à 6 chiffres<input v-model="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" required maxlength="6"></label><button class="button" :disabled="busy">Valider la double authentification</button></form></template></div>
    <div v-else><div class="notice"><strong>Session MFA validée. Autorisation contrôlée par le serveur.</strong><p>Les données sont chargées côté navigateur avec un jeton Bearer et sans cache. Ne laissez pas cette page ouverte sur un poste partagé.</p><button class="button button-outline" :disabled="loading || busy" @click="load">{{ loading ? 'Chargement…' : 'Charger / actualiser les données' }}</button></div><div v-if="dashboard" class="admin-stats"><div><strong>{{ dashboard.artisans }}</strong><span>Artisans · total API</span></div><div><strong>{{ dashboard.requests }}</strong><span>Demandes · total API</span></div><div><strong>{{ dashboard.reports }}</strong><span>Signalements · total API</span></div></div>
    <section v-if="catalog" class="catalog-editor"><div class="section-heading"><h2>Villes, quartiers et métiers</h2><label>Référentiel<select v-model="kind"><option value="cities">Villes</option><option value="neighborhoods">Quartiers</option><option value="categories">Métiers</option></select></label></div><div class="admin-catalog-grid"><div class="catalog-list"><p v-if="!rows.length">Aucune entrée. Créez la première dans le formulaire.</p><article v-for="row in rows" :key="row.id"><div><strong>{{ 'name' in row ? row.name : row.label }}</strong><small>{{ row.slug }} · {{ 'is_active' in row ? (row.is_active ? 'Actif' : 'Inactif') : (row.is_listed ? 'Publié' : 'Masqué') }}</small></div><button class="text-link" @click="edit(row as unknown as Record<string, unknown>)">Modifier<span class="sr-only"> {{ 'name' in row ? row.name : row.label }}</span></button></article></div><form class="form-card public-form" @submit.prevent="save"><h3>{{ editId ? 'Modifier l’entrée' : 'Nouvelle entrée' }}</h3><label>Nom / libellé<input v-model="label" required minlength="2" maxlength="100"></label><label>Slug<input v-model="slug" required pattern="[a-z0-9]+(-[a-z0-9]+)*" maxlength="120" placeholder="exemple-de-slug"><span class="field-hint">Minuscules, chiffres et tirets uniquement.</span></label><label v-if="kind === 'neighborhoods'">Ville de rattachement<select v-model="cityId" required :disabled="Boolean(editId)"><option value="" disabled>Choisir la ville</option><option v-for="c in catalog.cities" :key="c.id" :value="c.id">{{ c.name }}</option></select><span class="field-hint">Une entrée existante ne peut pas être déplacée.</span></label><template v-if="kind === 'cities'"><label class="checkbox-label"><input v-model="listed" type="checkbox"><span>Visible dans l’annuaire</span></label><label class="checkbox-label"><input v-model="accepts" type="checkbox"><span>Accepte les nouvelles demandes</span></label></template><label v-else class="checkbox-label"><input v-model="active" type="checkbox"><span>Entrée active</span></label><button class="button" :disabled="busy || !slugValid">{{ busy ? 'Enregistrement…' : 'Enregistrer' }}</button><button v-if="editId" type="button" class="text-link" @click="resetEditor">Annuler la modification</button></form></div></section>
    <div class="aside-note"><h2>Le reste du back-office est en attente</h2><p>Instruction des dossiers, documents, affectations, paiements, invitations et modération ne sont pas implémentés dans cette interface. Aucun écran de démonstration ne simule ces actions.</p></div></div>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p><p v-if="message" class="notice" role="status">{{ message }}</p><template #fallback><div class="notice">Initialisation sécurisée dans votre navigateur…</div></template></ClientOnly>
  </section>
</template>
