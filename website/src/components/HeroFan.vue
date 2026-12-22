<script setup lang="ts">
import { gameBySlug } from '../data/catalog'
import { screenshotOf, screenshotSize } from '../data/screenshots'
import type { Game } from '../data/types'

const slugs = ['kings', 'arrow-out', 'color-flow', 'tile-tray', 'power-climb']
const middle = (slugs.length - 1) / 2
const phones = slugs
  .map(gameBySlug)
  .filter((game): game is Game => game !== undefined)
  .map((game, index) => ({ game, offset: index - middle }))
</script>

<template>
  <ul class="fan" aria-label="Some of the games">
    <li
      v-for="{ game, offset } in phones"
      :key="game.id"
      :style="{ '--offset': offset, '--depth': Math.abs(offset) }"
    >
      <RouterLink :to="`/games/${game.slug}`">
        <img v-bind="screenshotSize" :src="screenshotOf(game)" :alt="game.title" />
      </RouterLink>
    </li>
  </ul>
</template>

<style scoped>
.fan {
  --phone: clamp(120px, 19vw, 230px);

  position: relative;
  height: calc(var(--phone) * 2.75);
  margin: 0;
  padding: 0;
  list-style: none;
}

li {
  position: absolute;
  left: calc(50% - var(--phone) / 2);
  top: 0;
  z-index: calc(5 - var(--depth));
  width: var(--phone);
  transform: translate(calc(var(--offset) * 82%), calc(var(--depth) * var(--depth) * 3.2%))
    rotate(calc(var(--offset) * 5deg));
  transition: transform 0.5s var(--ease-out);
}

li:is(:hover, :focus-within) {
  transform: translate(calc(var(--offset) * 82%), calc(var(--depth) * var(--depth) * 3.2% - 3%))
    rotate(calc(var(--offset) * 3deg));
}

a {
  display: block;
  border-radius: calc(var(--phone) * 0.13);
}

img {
  border: 1px solid rgb(255 255 255 / 20%);
  border-radius: inherit;
  box-shadow: 0 24px 48px rgb(0 0 0 / 55%);
}

@media (prefers-reduced-motion: no-preference) {
  li {
    animation: deal 1.1s var(--ease-out) backwards;
  }
}

/* The phones start as one stack and are dealt out like cards. */
@keyframes deal {
  from {
    transform: translate(0, 4%) rotate(0deg);
  }
}
</style>
