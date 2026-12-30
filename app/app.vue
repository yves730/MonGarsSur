<script setup lang="ts">
const open = ref(false)
const route = useRoute()
watch(() => route.fullPath, () => { open.value = false })
useHead({ link: [{ rel: 'icon', type: 'image/svg+xml', href: '/favicon.svg' }] })
</script>
<template>
  <a href="#contenu" class="skip-link">Aller au contenu</a>
  <header class="site-header">
    <div class="shell header-inner">
      <NuxtLink to="/" class="brand" aria-label="MonGarsSûr, accueil"><span class="brand-mark"><AppIcon name="tool" :size="22" /></span>MonGars<span class="brand-end">Sûr<span class="brand-dot">.</span></span></NuxtLink>
      <button class="menu-toggle" :aria-expanded="open" aria-controls="navigation" :aria-label="open ? 'Fermer le menu' : 'Ouvrir le menu'" @click="open = !open" @keydown.esc="open = false"><AppIcon :name="open ? 'close' : 'menu'" /></button>
      <nav id="navigation" :class="['main-nav', { open }]" aria-label="Navigation principale" @keydown.esc="open = false">
        <NuxtLink to="/#annuaire" @click="open = false">Trouver un artisan</NuxtLink>
        <NuxtLink to="/#comment-ca-marche" @click="open = false">Comment ça marche</NuxtLink>
        <NuxtLink to="/devenir-artisan">Vous êtes artisan ?</NuxtLink>
        <NuxtLink to="/demande" class="button button-small">J’ai une panne <AppIcon name="arrow" :size="17" /></NuxtLink>
      </nav>
    </div>
  </header>
  <main id="contenu" tabindex="-1"><NuxtPage /></main>
  <footer class="site-footer">
    <div class="shell footer-grid"><div><NuxtLink to="/" class="brand">MonGarsSûr<span class="brand-dot">.</span></NuxtLink><p>Le bon contact.<br>Le travail commence par la confiance.</p><span class="eyebrow">Pensé pour le Cameroun</span></div><div><h2>Un coup de main</h2><NuxtLink to="/#annuaire">L’annuaire</NuxtLink><NuxtLink to="/demande">Décrire une panne</NuxtLink><NuxtLink to="/devenir-artisan">Devenir artisan</NuxtLink></div><div><h2>En toute transparence</h2><NuxtLink to="/signaler">Faire un signalement</NuxtLink><NuxtLink to="/confidentialite">Confidentialité · projet</NuxtLink><NuxtLink to="/conditions">Conditions · projet</NuxtLink><NuxtLink to="/admin">Administration</NuxtLink></div></div>
    <div class="shell footer-bottom"><span>MonGarsSûr · Version de préparation</span><span>La disponibilité se confirme, elle ne se promet pas.</span></div>
  </footer>
</template>
