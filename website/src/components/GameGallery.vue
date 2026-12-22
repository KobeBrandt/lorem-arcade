<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import { filters, gamesIn, pickSurprise, type Filter } from '../data/catalog'
import AppIcon from './AppIcon.vue'
import GameTile from './GameTile.vue'

const router = useRouter()
const filter = ref<Filter>('all')
const shown = computed(() => gamesIn(filter.value))

function surprise() {
  const game = pickSurprise(shown.value)
  if (game) void router.push(`/games/${game.slug}`)
}
</script>

<template>
  <div class="controls">
    <div class="filters" role="group" aria-label="Kind of game">
      <button
        v-for="{ id, label } in filters"
        :key="id"
        type="button"
        class="chip"
        :aria-pressed="filter === id"
        @click="filter = id"
      >
        {{ label }} <span class="count">{{ gamesIn(id).length }}</span>
      </button>
    </div>
    <button type="button" class="button" @click="surprise"><AppIcon name="shuffle" /> Surprise me</button>
  </div>
  <ul class="grid">
    <li v-for="game in shown" :key="game.id"><GameTile :game="game" /></li>
  </ul>
</template>

<style scoped>
.controls {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 1rem;
  margin-block: 1.75rem 2.25rem;
}

.filters {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.chip {
  min-height: 44px;
  padding: 0.4rem 1.1rem;
  border: 1px solid var(--glass-border);
  border-radius: var(--radius-pill);
  font: inherit;
  font-weight: 500;
  color: var(--text);
  background: var(--glass-fill-low);
  cursor: pointer;
  transition: background-color 0.2s;
}

.chip:hover {
  background: var(--glass-fill);
}

.chip[aria-pressed='true'] {
  border-color: transparent;
  color: var(--text-on-accent);
  background: var(--mint);
}

.count {
  margin-left: 0.2rem;
  font-variant-numeric: tabular-nums;
  opacity: 0.72;
}

.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(240px, 44%), 1fr));
  gap: 2.75rem 1.5rem;
  margin: 0;
  padding: 0;
  list-style: none;
}

@media (max-width: 520px) {
  .grid {
    gap: 2rem 1rem;
  }
}
</style>
