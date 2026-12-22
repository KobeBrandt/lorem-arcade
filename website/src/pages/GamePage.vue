<script setup lang="ts">
import { computed, nextTick, ref, useTemplateRef } from 'vue'
import AppIcon from '../components/AppIcon.vue'
import GamePlayer from '../components/GamePlayer.vue'
import { extraLabels, neighboursOf } from '../data/catalog'
import type { Game } from '../data/types'

const props = defineProps<{ game: Game }>()
const neighbours = computed(() => neighboursOf(props.game))
const playing = ref(false)
const page = useTemplateRef('page')

/** Makes room for the large player and brings it into view. */
async function showPlayer() {
  playing.value = true
  await nextTick()
  page.value?.querySelector('.player')?.scrollIntoView({ block: 'center' })
}
</script>

<template>
  <article ref="page" class="page game" :class="{ playing }">
    <header>
      <h1>{{ game.title }}</h1>
      <p class="tagline">{{ game.tagline }}</p>
      <ul v-if="game.extras.length" class="extras" aria-label="Also in this game">
        <li v-for="extra in game.extras" :key="extra">{{ extraLabels[extra] }}</li>
      </ul>
    </header>
    <GamePlayer class="player" :game="game" @play="showPlayer" />
    <section class="rules" aria-labelledby="rules-title">
      <h2 id="rules-title">How to play</h2>
      <p v-for="rule in game.rules" :key="rule">{{ rule }}</p>
      <p class="muted">Progress in the browser stays in this browser. It does not sync with the Android app.</p>
    </section>
  </article>
  <nav class="page neighbours" aria-label="More games">
    <RouterLink :to="`/games/${neighbours.previous.slug}`">
      <AppIcon name="previous" /> <span class="visually-hidden">Previous game: </span>{{ neighbours.previous.title }}
    </RouterLink>
    <RouterLink to="/#games">All games</RouterLink>
    <RouterLink :to="`/games/${neighbours.next.slug}`">
      <span class="visually-hidden">Next game: </span>{{ neighbours.next.title }} <AppIcon name="next" />
    </RouterLink>
  </nav>
</template>

<style scoped>
.game {
  display: grid;
  grid-template: 'head player' auto 'rules player' 1fr / 1fr minmax(320px, 420px);
  gap: 2.5rem clamp(2rem, 7vw, 6rem);
  padding-top: 2.5rem;
}

header {
  grid-area: head;
}

.player {
  grid-area: player;
  align-self: start;
}

.rules {
  grid-area: rules;
}

h1 {
  font-size: clamp(2.75rem, 7vw, 5rem);
  font-weight: 800;
  letter-spacing: -0.035em;
}

.tagline {
  margin-top: 1rem;
  max-width: 40ch;
  font-size: 1.3rem;
  line-height: 1.45;
}

.extras {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin: 1.5rem 0 0;
  padding: 0;
  list-style: none;
}

.extras li {
  padding: 0.3rem 0.9rem;
  border: 1px solid var(--glass-border);
  border-radius: var(--radius-pill);
  font-size: 0.95rem;
  background: var(--glass-fill-low);
}

.rules h2 {
  font-size: 1.6rem;
}

.rules p {
  margin-top: 1rem;
  max-width: 66ch;
}

.neighbours {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 0.5rem 1.5rem;
  margin-top: 5rem;
}

.neighbours a {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  min-height: 44px;
  font-weight: 500;
}

@media (min-width: 920px) and (min-height: 580px) {
  .game.playing {
    grid-template: 'player player' auto 'head rules' auto / 1fr 1fr;
    width: min(100% - 3rem, 1800px);
  }
}

@media (max-width: 799px) {
  .game {
    grid-template: 'head' 'player' 'rules' / minmax(0, 1fr);
    padding-top: 1.5rem;
  }
}
</style>
