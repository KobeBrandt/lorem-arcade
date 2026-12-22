<script setup lang="ts">
import { computed } from 'vue'
import { useAppFrame } from '../composables/useAppFrame'
import { playUrl } from '../data/catalog'
import { screenshotOf, screenshotSize } from '../data/screenshots'
import type { Game } from '../data/types'
import AppIcon from './AppIcon.vue'

const props = defineProps<{ game: Game }>()
const emit = defineEmits<{ play: [] }>()

/** From this width the game plays in the page; phones open it full screen. */
const INLINE_QUERY = '(min-width: 800px)'

const { state, start, onFrameLoad } = useAppFrame()
const url = computed(() => playUrl(props.game))

function play(event: MouseEvent) {
  const newTab = event.ctrlKey || event.metaKey || event.shiftKey
  if (newTab || !window.matchMedia(INLINE_QUERY).matches) return
  event.preventDefault()
  start()
  emit('play')
}
</script>

<template>
  <div class="player" :class="{ playing: state !== 'idle' }">
    <div class="screen">
      <iframe
        v-if="state !== 'idle'"
        :src="url"
        :title="`${game.title}, playable`"
        allow="autoplay; clipboard-read; clipboard-write; web-share"
        @load="onFrameLoad"
      />
      <div v-if="state !== 'ready'" class="poster">
        <img v-bind="screenshotSize" :src="screenshotOf(game)" :alt="`${game.title} on a phone`" />
        <a v-if="state === 'idle'" class="button primary" :href="url" @click="play">
          <AppIcon name="play" /> Play {{ game.title }}
        </a>
        <p v-else class="status" role="status">
          <template v-if="state === 'loading'">Loading the game…</template>
          <template v-else>This takes longer than usual. <a :href="url">Open it full screen</a> instead.</template>
        </p>
      </div>
    </div>
    <a v-if="state !== 'idle'" class="full" :href="url"><AppIcon name="expand" /> Full screen</a>
  </div>
</template>

<style scoped>
.player {
  --height: min(860px, 100dvh - 6rem);

  display: grid;
  justify-items: center;
  gap: 0.75rem;
}

.screen {
  position: relative;
  overflow: hidden;
  width: min(100%, var(--height) * 0.45);
  min-width: min(100%, 320px);
  aspect-ratio: 9 / 20;
  border: 1px solid rgb(255 255 255 / 20%);
  border-radius: 36px;
  background: var(--bg-deep);
  box-shadow: 0 30px 60px rgb(0 0 0 / 50%);
}

iframe,
.poster,
.poster img {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  border: 0;
}

.poster img {
  object-fit: cover;
}

.poster::after {
  content: '';
  position: absolute;
  inset: 70% 0 0;
  background: linear-gradient(transparent, var(--bg-deep) 85%);
}

.poster .button,
.status {
  z-index: 1;
  position: absolute;
  left: 50%;
  bottom: 2rem;
  translate: -50% 0;
  white-space: nowrap;
}

.poster .button {
  box-shadow: 0 10px 30px rgb(0 0 0 / 60%);
}

.status {
  width: calc(100% - 2.5rem);
  padding: 0.75rem 1rem;
  border: 1px solid var(--glass-border);
  border-radius: 20px;
  text-align: center;
  white-space: normal;
  background: var(--bg-mid);
}

/* From this size the app shows its PC layout: the board beside a panel. */
@media (min-width: 920px) and (min-height: 580px) {
  .playing .screen {
    width: 100%;
    height: min(100dvh - 7rem, 62vw);
    aspect-ratio: auto;
    border-radius: 24px;
  }

  .playing .poster img {
    object-fit: contain;
  }

  .playing .poster::after {
    content: none;
  }
}

.full {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  min-height: 44px;
}
</style>
