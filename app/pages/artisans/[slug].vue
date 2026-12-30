<script setup lang="ts">
import type { ArtisanDetail } from '~/types/api'
const route = useRoute()
const { data: response, error, refresh } = await useFetch<{ data: ArtisanDetail }>(() => `/api/artisans/${encodeURIComponent(String(route.params.slug))}`, { cache: 'no-store' })
const { data: catalog } = await useCatalog()
const artisan = computed(() => response.value?.data)
const contactBusy = ref(false); const contactError = ref('')
const contactUrl = ref('')
watch(() => route.params.slug, () => { contactUrl.value = ''; contactError.value = '' })
const trades = computed(() => catalog.value?.data.categories.filter(c => artisan.value?.category_ids.includes(c.id)).map(c => c.label).join(', '))
const zones = computed(() => catalog.value?.data.neighborhoods.filter(n => artisan.value?.neighborhood_ids.includes(n.id)).map(n => `${n.name}${catalog.value?.data.cities.find(c => c.id === n.city_id)?.name ? ` (${catalog.value.data.cities.find(c => c.id === n.city_id)?.name})` : ''}`).join(', '))
useSeoMeta({ title: () => artisan.value ? `${artisan.value.public_name} · MonGarsSûr` : 'Profil indisponible · MonGarsSûr' })
async function prepareContact() {
  if (contactBusy.value) return
  contactBusy.value = true; contactError.value = ''; contactUrl.value = ''
  try {
    // A fresh public-detail read rechecks current publication before exposing contact.
    const latest = await $fetch<{ data: ArtisanDetail }>(`/api/artisans/${encodeURIComponent(String(route.params.slug))}`, { cache: 'no-store' })
    if (!latest.data.identity_checked) throw new Error('unverified')
    const phone = latest.data.whatsapp_phone.replace(/[\s()+.-]/g, '')
    if (!/^[1-9]\d{7,14}$/.test(phone)) throw new Error('phone')
    contactUrl.value = `https://wa.me/${phone}?text=${encodeURIComponent(`Bonjour ${latest.data.public_name}, je vous contacte depuis MonGarsSûr au sujet d’une intervention.`)}`
  } catch { contactError.value = 'Le contact n’est pas disponible ou ce profil n’est plus publié. Actualisez la fiche avant de réessayer.' }
  finally { contactBusy.value = false }
}
</script>
<template>
  <div class="shell section"><NuxtLink to="/#annuaire" class="text-link">← Retour à l’annuaire</NuxtLink>
    <div v-if="error || !artisan" class="empty-state"><AppIcon name="tool" :size="40" /><h1 class="small-title">Ce profil n’est pas accessible.</h1><p>Il peut avoir été retiré de la publication ou le service peut être indisponible. Aucun contact n’est proposé sans fiche publique valide.</p><button class="button" @click="refresh()">Actualiser</button></div>
    <div v-else class="detail-grid"><article><p class="eyebrow">{{ trades || 'Profil artisan' }}</p><h1 class="page-title">{{ artisan.public_name }}</h1><p class="location"><AppIcon name="pin" :size="20" />{{ zones || 'Zones non renseignées' }}</p><div class="badge-row"><span v-if="artisan.identity_checked" class="badge">Identité contrôlée</span><span v-if="artisan.professional_document_checked" class="badge">Justificatif professionnel contrôlé</span><span v-if="artisan.sponsored" class="badge badge-coral">Sponsorisé · visibilité payante</span></div><p class="detail-bio">{{ artisan.bio }}</p><div class="facts"><div><span>Expérience déclarée</span><strong>{{ artisan.experience_years !== null ? `${artisan.experience_years} an(s)` : 'Non renseignée' }}</strong></div><div><span>Prix indicatifs</span><strong>{{ artisan.indicative_pricing || 'À discuter sur devis' }}</strong></div></div><h2>Les réalisations</h2><div v-if="artisan.photos?.some(p => publicPhoto(p))" class="photo-grid"><template v-for="(photo, i) in artisan.photos" :key="i"><img v-if="publicPhoto(photo)" :src="publicPhoto(photo)" :alt="`Photo publique de ${artisan.public_name}, ${i + 1}`" loading="lazy" width="600" height="450"></template></div><p v-else class="muted">Aucune photographie publique pour le moment.</p><h2>Les avis publiés</h2><p v-if="artisan.rating_count > 0 && artisan.rating_avg !== null" class="rating"><AppIcon name="star" />{{ Number(artisan.rating_avg).toFixed(1) }} / 5 · {{ artisan.rating_count }} avis publiés</p><p v-else class="muted">Pas encore d’avis.</p><article v-for="(review, i) in artisan.reviews" :key="i" class="review"><strong>{{ review.display_name }}</strong><span>{{ review.rating }} / 5 · {{ new Date(review.created_at).toLocaleDateString('fr-FR') }}</span><p>{{ review.published_comment }}</p><small>Avis recueilli après une intervention suivie par MonGarsSûr.</small></article></article>
    <aside class="contact-panel"><span class="empty-icon"><AppIcon name="chat" :size="30" /></span><h2>Parlons de vos travaux.</h2><p>Décrivez votre besoin et confirmez ensemble la disponibilité, le devis et les frais de déplacement.</p><template v-if="artisan.identity_checked"><button class="button" :disabled="contactBusy" @click="prepareContact">{{ contactBusy ? 'Vérification du profil…' : 'Préparer le contact WhatsApp' }}<AppIcon name="chat" :size="19" /></button><a v-if="contactUrl" :href="contactUrl" target="_blank" rel="noopener noreferrer" class="button button-outline" @click="contactUrl = ''">Ouvrir WhatsApp ↗</a></template><p v-else class="notice">Le contact est indisponible tant que le contrôle d’identité n’est pas confirmé.</p><p v-if="contactError" role="alert" class="form-error">{{ contactError }}</p><hr><p class="fine-print">Le contrôle d’identité porte sur la cohérence apparente des pièces et la confirmation du contact. Il ne garantit ni qualification ni qualité future. Un justificatif examiné n’est pas nécessairement authentifié auprès de l’émetteur.</p><NuxtLink :to="{ path: '/signaler', query: { artisan: artisan.id } }" class="text-link">Signaler un problème</NuxtLink></aside></div>
  </div>
</template>
