<script setup lang="ts">
import { contactEmail, licenseUrl, repositoryUrl } from '../data/links'
</script>

<template>
  <footer class="page footer">
    <p class="muted">© 2026 KBrandt.dev. Free software under the <a :href="licenseUrl">GPL</a>.</p>
    <nav aria-label="Footer">
      <RouterLink to="/privacy">Privacy statement</RouterLink>
      <a :href="repositoryUrl">Source code</a>
      <a :href="`mailto:${contactEmail}`">Contact</a>
    </nav>
  </footer>
</template>

<style scoped>
.footer {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 0.5rem 2rem;
  margin-top: 7rem;
  padding-block: 2rem;
  border-top: 1px solid var(--glass-border);
}

nav {
  display: flex;
  flex-wrap: wrap;
  column-gap: 1.75rem;
}

nav a {
  padding-block: 0.25rem;
}
</style>
