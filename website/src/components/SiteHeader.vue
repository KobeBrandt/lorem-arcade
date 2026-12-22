<script setup lang="ts">
import { downloadUrl } from '../data/links'
</script>

<template>
  <header class="page header">
    <RouterLink class="brand" to="/">
      <img :src="'/icon-192.png'" alt="" width="40" height="40" />
      <span>Lorem Arcade</span>
    </RouterLink>
    <nav aria-label="Main">
      <RouterLink to="/#games">Games</RouterLink>
      <RouterLink to="/#fair-play">Fair play</RouterLink>
      <RouterLink to="/privacy">Privacy</RouterLink>
      <a class="download" :href="downloadUrl">Download</a>
    </nav>
  </header>
</template>

<style scoped>
.header {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.25rem 2rem;
  padding-block: 1.25rem;
}

.brand {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  font-size: 1.15rem;
  font-weight: 700;
  text-decoration: none;
}

.brand img {
  border-radius: 10px;
}

nav {
  display: flex;
  flex-wrap: wrap;
  column-gap: 1.75rem;
}

nav a {
  padding-block: 0.65rem;
  color: var(--text-muted);
  text-decoration: none;
  transition: color 0.2s;
}

nav a:hover {
  color: var(--text);
}

nav .download {
  color: var(--mint);
}

@media (max-width: 420px) {
  nav {
    column-gap: 1.15rem;
  }
}
</style>
