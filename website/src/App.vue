<script setup lang="ts">
import { nextTick, useTemplateRef, watch } from 'vue'
import { useRoute } from 'vue-router'
import SiteFooter from './components/SiteFooter.vue'
import SiteHeader from './components/SiteHeader.vue'

const route = useRoute()
const main = useTemplateRef('main')

// Keyboard and screen reader users start at the top of the new page.
watch(
  () => route.path,
  async (_path, previous) => {
    await nextTick()
    if (previous && !route.hash) main.value?.focus({ preventScroll: true })
  },
)
</script>

<template>
  <a class="skip" href="#main">Skip to content</a>
  <SiteHeader />
  <main id="main" ref="main" tabindex="-1">
    <RouterView v-slot="{ Component }">
      <component :is="Component" :key="route.path" />
    </RouterView>
  </main>
  <SiteFooter />
</template>

<style scoped>
.skip {
  position: absolute;
  left: 1rem;
  top: -4rem;
  z-index: 10;
  padding: 0.75rem 1.25rem;
  border-radius: var(--radius-pill);
  color: var(--text-on-accent);
  background: var(--mint);
}

.skip:focus {
  top: 1rem;
}
</style>
