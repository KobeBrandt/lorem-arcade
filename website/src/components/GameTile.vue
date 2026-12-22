<script setup lang="ts">
import { screenshotOf, screenshotSize } from '../data/screenshots'
import type { Game } from '../data/types'

defineProps<{ game: Game }>()
</script>

<template>
  <RouterLink class="tile" :to="`/games/${game.slug}`">
    <span class="board">
      <img
        v-bind="screenshotSize"
        :src="screenshotOf(game)"
        alt=""
        loading="lazy"
        :style="{ objectPosition: `50% ${game.boardPosition}%` }"
      />
    </span>
    <h3>{{ game.title }}</h3>
    <p class="muted">{{ game.tagline }}</p>
  </RouterLink>
</template>

<style scoped>
.tile {
  display: block;
  border-radius: var(--radius-card);
  text-decoration: none;
}

.board {
  display: block;
  overflow: hidden;
  aspect-ratio: 1;
  border: 1px solid var(--glass-border);
  border-radius: var(--radius-card);
  background: var(--bg-deep);
  transition: border-color 0.2s;
}

img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  transition: scale 0.6s var(--ease-out);
}

.tile:hover .board {
  border-color: var(--mint);
}

.tile:hover img {
  scale: 1.04;
}

h3 {
  margin-top: 1rem;
  font-size: 1.25rem;
}

p {
  margin-top: 0.35rem;
  line-height: 1.45;
}

@media (max-width: 520px) {
  p {
    font-size: 0.9rem;
  }
}
</style>
