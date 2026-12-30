<script setup lang="ts">
import { readReviewInvitation } from '~/utils/review-invitation'
const props = defineProps<{ kind: 'request' | 'report' | 'review' }>()
const route = useRoute()
const { data: response, error: catalogError, refresh } = await useCatalog()
const catalog = computed(() => response.value?.data)
const city = ref(''); const neighborhood = ref(''); const category = ref('')
const cities = computed(() => catalog.value?.cities.filter(c => c.is_listed && c.accepts_requests) || [])
const neighborhoods = computed(() => catalog.value?.neighborhoods.filter(n => n.is_active && n.city_id === city.value) || [])
const categories = computed(() => catalog.value?.categories.filter(c => c.is_active) || [])
watch(city, () => { neighborhood.value = '' })
const name = ref(''); const phone = ref(''); const description = ref(''); const reason = ref(''); const rating = ref('')
const artisanId = ref(typeof route.query.artisan === 'string' ? route.query.artisan : '')
const token = ref('')
// Le fragment reste dans le navigateur, contrairement aux paramètres de requête.
onMounted(() => {
  if (props.kind !== 'review') return
  const invitation = readReviewInvitation(window.location.href)
  token.value = invitation.token
  window.history.replaceState(window.history.state, '', invitation.cleanPath)
})
const pending = ref(false); const failure = ref(''); const done = ref(false); const reference = ref('')
const acknowledged = ref(false)
const ready = computed(() => props.kind !== 'request' || Boolean(city.value && neighborhood.value && category.value && !catalogError.value))
async function submit() {
  if (pending.value || done.value || !ready.value) return
  pending.value = true; failure.value = ''
  try {
    const body = props.kind === 'request'
      ? { client_name: name.value.trim(), client_whatsapp: phone.value.trim(), category_id: category.value, neighborhood_id: neighborhood.value, description: description.value.trim() }
      : props.kind === 'report'
        ? { artisan_id: artisanId.value.trim(), reporter_contact: phone.value.trim(), reason: reason.value, description: description.value.trim() }
        : { token: token.value.trim(), rating: Number(rating.value), display_name: name.value.trim(), comment: description.value.trim() }
    const endpoint = props.kind === 'request' ? '/api/requests' : props.kind === 'report' ? '/api/reports' : '/api/reviews'
    const result = await $fetch<{ data: { reference?: string; received?: boolean } }>(endpoint, { method: 'POST', body })
    if (props.kind === 'request' ? !result.data.reference : result.data.received !== true) throw new Error('Unexpected response')
    reference.value = result.data.reference || ''; done.value = true; token.value = ''
    name.value = ''; phone.value = ''; description.value = ''
  } catch (error) { failure.value = apiMessage(error) }
  finally { pending.value = false }
}
</script>
<template>
  <div v-if="done" class="success-state" role="status"><AppIcon name="check" :size="48" /><h2>{{ kind === 'request' ? 'Votre demande est enregistrée.' : kind === 'report' ? 'Votre signalement a été reçu.' : 'Merci pour votre retour.' }}</h2><p v-if="reference">Votre référence : <strong>{{ reference }}</strong>. Conservez-la pour vos échanges ; elle ne donne pas accès à vos données.</p><p>{{ kind === 'request' ? 'Une prise en charge humaine est nécessaire. Aucune disponibilité ou intervention immédiate n’est garantie.' : kind === 'report' ? 'Un examen humain est nécessaire. Le dépôt ne suspend pas automatiquement un profil.' : 'Votre avis doit être examiné avant une éventuelle publication. Il n’est pas encore public.' }}</p><NuxtLink to="/" class="button button-outline">Retour à l’accueil <AppIcon name="arrow" :size="18" /></NuxtLink></div>
  <form v-else class="public-form" @submit.prevent="submit">
    <div v-if="kind === 'request' && (catalogError || !cities.length || !categories.length)" class="notice" role="status"><strong>{{ catalogError ? 'Le service est en cours de configuration ou indisponible.' : 'Aucune zone ou aucun métier n’accepte actuellement de demande.' }}</strong><p>L’envoi est désactivé tant que des choix valides ne sont pas disponibles. Votre saisie reste ici.</p><button type="button" class="text-link" @click="refresh()">Actualiser les choix</button></div>
    <template v-if="kind === 'request'"><div class="form-two"><label>Votre prénom ou nom<input v-model="name" name="client_name" autocomplete="name" required minlength="2" maxlength="100" placeholder="Comment vous appeler ?"></label><label>Votre numéro WhatsApp<input v-model="phone" name="client_whatsapp" type="tel" autocomplete="tel" required maxlength="30" placeholder="+237 6…"></label></div><label>Le métier recherché<select v-model="category" required><option value="" disabled>Choisir un métier</option><option v-for="c in categories" :key="c.id" :value="c.id">{{ c.label }}</option></select></label><div class="form-two"><label>Votre ville<select v-model="city" required><option value="" disabled>Choisir une ville ouverte</option><option v-for="c in cities" :key="c.id" :value="c.id">{{ c.name }}</option></select></label><label>Votre quartier<select v-model="neighborhood" required :disabled="!city"><option value="" disabled>Choisir un quartier</option><option v-for="n in neighborhoods" :key="n.id" :value="n.id">{{ n.name }}</option></select></label></div></template>
    <template v-if="kind === 'report'"><label>Identifiant de l’artisan<input v-model="artisanId" name="artisan_id" required maxlength="36" placeholder="Identifiant transmis depuis sa fiche" pattern="[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"><span class="field-hint">Depuis sa fiche publique, utilisez « Signaler un problème » pour préremplir ce champ. Ce canal nécessite un artisan publié.</span></label><label>Un contact pour vous répondre<input v-model="phone" name="reporter_contact" required maxlength="200" placeholder="Numéro WhatsApp ou adresse e-mail"></label><label>Motif<select v-model="reason" required><option value="" disabled>Choisir un motif</option><option value="IDENTITY_CONCERN">Doute sur l’identité</option><option value="SERVICE_DISPUTE">Problème lors d’une intervention</option><option value="INAPPROPRIATE_BEHAVIOR">Comportement inapproprié</option><option value="OTHER">Autre problème</option></select></label></template>
    <template v-if="kind === 'review'"><label>Votre invitation<input v-model="token" name="token" required autocomplete="off" spellcheck="false" maxlength="512" placeholder="Le code de votre invitation individuelle"></label><p class="fine-print">Aucune donnée de l’intervention n’est révélée par ce lien. L’invitation est utilisée uniquement lors de l’envoi.</p><label>Nom affiché avec votre avis<input v-model="name" name="display_name" required minlength="2" maxlength="100" autocomplete="nickname" placeholder="Un prénom suffit"></label><fieldset class="rating-picker"><legend>Votre note</legend><label v-for="n in 5" :key="n" :class="{ active: rating === String(n) }"><input v-model="rating" type="radio" name="rating" :value="String(n)" required><span>{{ n }} <AppIcon name="star" :size="16" /></span></label></fieldset></template>
    <label>{{ kind === 'request' ? 'Que se passe-t-il ?' : kind === 'report' ? 'Décrivez les faits' : 'Votre retour sur l’intervention' }}<textarea v-model="description" :name="kind === 'review' ? 'comment' : 'description'" rows="5" required :minlength="kind === 'review' ? 2 : 10" maxlength="2000" :placeholder="kind === 'request' ? 'Le problème, depuis quand, les précisions utiles…' : 'Restez factuel et évitez les informations personnelles de tiers.'"></textarea><span class="field-hint">{{ description.length }} / 2 000 caractères · N’ajoutez pas de pièce d’identité ou d’information sensible.</span></label>
    <p v-if="kind === 'request'" class="fine-print">L’ajout de photos est reporté : aucun téléversement non sécurisé n’est proposé.</p>
    <label class="checkbox-label"><input v-model="acknowledged" type="checkbox" required><span>J’ai lu la <NuxtLink to="/confidentialite">notice de confidentialité en projet</NuxtLink> et les <NuxtLink to="/conditions">conditions en projet</NuxtLink>. L’identité et le contact de l’exploitant restent à confirmer avant ouverture publique.</span></label>
    <p v-if="failure" class="form-error" role="alert">{{ failure }}</p>
    <button class="button" :disabled="pending || !ready || !acknowledged">{{ pending ? 'Envoi en cours…' : kind === 'request' ? 'Envoyer ma demande' : kind === 'report' ? 'Transmettre le signalement' : 'Envoyer mon avis' }}<AppIcon name="arrow" :size="20" /></button>
    <p class="fine-print">{{ kind === 'request' ? 'Sans garantie de délai. Ne soumettez pas à nouveau après confirmation.' : kind === 'report' ? 'Vos coordonnées ne sont pas publiées dans l’annuaire.' : 'Une invitation individuelle valide est nécessaire. Un seul avis par intervention.' }}</p>
  </form>
</template>
