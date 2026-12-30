<script setup lang="ts">
import type { Artisan, Catalog } from '~/types/api'
const props = defineProps<{ artisan: Artisan; catalog?: Catalog }>()
const category = computed(() => props.catalog?.categories.find(c => c.id === props.artisan.primary_category_id)?.label || 'Artisan')
const neighborhood = computed(() => props.catalog?.neighborhoods.find(n => n.id === props.artisan.primary_neighborhood_id))
const city = computed(() => props.catalog?.cities.find(c => c.id === neighborhood.value?.city_id)?.name)
</script>
<template>
  <article class="artisan-card">
    <NuxtLink :to="`/artisans/${encodeURIComponent(artisan.slug)}`" class="artisan-image" tabindex="-1" aria-hidden="true"><img v-if="publicPhoto(artisan.photos?.[0])" :src="publicPhoto(artisan.photos[0])" alt="" loading="lazy" width="480" height="320"><div v-else class="portrait-placeholder"><AppIcon name="tool" :size="48" /><span>Le savoir-faire près de chez vous</span></div><span v-if="artisan.sponsored" class="sponsor-label">Sponsorisé</span></NuxtLink>
    <div class="artisan-body"><p class="eyebrow">{{ category }}</p><h3><NuxtLink :to="`/artisans/${encodeURIComponent(artisan.slug)}`">{{ artisan.public_name }} <AppIcon name="arrow" :size="21" /></NuxtLink></h3><p class="location"><AppIcon name="pin" :size="16" />{{ [neighborhood?.name, city].filter(Boolean).join(', ') || 'Zone sur la fiche' }}</p><span v-if="artisan.identity_checked" class="badge" title="CNI et selfie examinés manuellement, contact confirmé. Ce n’est pas une garantie de compétence."><AppIcon name="check" :size="15" />Identité contrôlée</span><p class="rating"><template v-if="artisan.rating_count > 0 && artisan.rating_avg !== null"><AppIcon name="star" :size="15" />{{ Number(artisan.rating_avg).toFixed(1) }} <span>· {{ artisan.rating_count }} avis publiés</span></template><span v-else>Pas encore d’avis</span></p></div>
  </article>
</template>
