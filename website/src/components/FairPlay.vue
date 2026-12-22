<script setup lang="ts">
const promises = [
  { title: 'No ads and no purchases', text: 'Nothing to buy, no premium version, no coins or gems for real money.' },
  { title: 'No tracking', text: 'No analytics and no accounts. Your progress stays on your device.' },
  { title: 'No pressure to come back', text: 'No daily rewards and no notifications. The daily puzzle is there when you want it, and a missed day costs nothing.' },
  { title: 'No waiting', text: 'No energy and no lives that refill over time. Lose a level and you can retry it right away.' },
  { title: 'Everything is earned by playing', text: 'Themes, backgrounds, sounds, music and celebrations unlock with stars, never with money.' },
  { title: 'No dead ends', text: 'Play any level you reached again. Lose one three times in a row and you can skip it and come back later.' },
  { title: 'Your progress is yours', text: 'Back it up and restore it from Settings, without an account.' },
]
</script>

<template>
  <section id="fair-play" class="page fair" aria-labelledby="fair-title">
    <div class="intro">
      <h2 id="fair-title">You play because you feel like it</h2>
      <p class="muted">Not because the app pulls you back. A feature that only works by nagging, guilt or paying does not go in.</p>
    </div>
    <dl>
      <div v-for="{ title, text } in promises" :key="title">
        <dt>{{ title }}</dt>
        <dd class="muted">{{ text }}</dd>
      </div>
    </dl>
  </section>
</template>

<style scoped>
.fair {
  display: grid;
  grid-template-columns: 5fr 7fr;
  gap: 2.5rem 5rem;
  margin-top: 8rem;
  scroll-margin-top: 2rem;
}

.intro {
  position: sticky;
  top: 3rem;
  align-self: start;
}

.intro p {
  margin-top: 1.25rem;
  max-width: 38ch;
  font-size: 1.1rem;
}

dl {
  margin: 0;
}

dl > div {
  padding-block: 1.25rem;
  border-top: 1px solid var(--glass-border);
}

dl > div:first-child {
  padding-top: 0;
  border-top: 0;
}

dt {
  font-size: 1.25rem;
  font-weight: 700;
}

dd {
  margin: 0.3rem 0 0;
  max-width: 60ch;
}

@media (max-width: 800px) {
  .fair {
    grid-template-columns: 1fr;
    margin-top: 6rem;
  }

  .intro {
    position: static;
  }
}
</style>
