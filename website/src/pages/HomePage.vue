<script setup lang="ts">
import FairPlay from '../components/FairPlay.vue'
import GameGallery from '../components/GameGallery.vue'
import GetTheApp from '../components/GetTheApp.vue'
import HeroFan from '../components/HeroFan.vue'
import { games } from '../data/games'
</script>

<template>
  <section class="hero" aria-labelledby="hero-title">
    <div class="page words">
      <h1 id="hero-title">Lorem Arcade</h1>
      <p class="muted">
        <span>{{ games.length }} small puzzle and arcade games.</span>
        <span>No ads, no accounts, nothing to buy.</span>
      </p>
      <div class="actions">
        <a class="button primary" href="#games">Pick a game to play</a>
        <a class="button" href="#download">Get the Android app</a>
      </div>
    </div>
    <HeroFan />
  </section>
  <section id="games" class="page games" aria-labelledby="games-title">
    <h2 id="games-title">All {{ games.length }} games, right here</h2>
    <p class="muted">Every game plays in your browser. Stars from every game add up and unlock color themes for all of them.</p>
    <GameGallery />
  </section>
  <FairPlay />
  <GetTheApp />
</template>

<style scoped>
.hero {
  overflow: hidden;
  padding-top: clamp(2rem, 6vw, 4.5rem);
}

.words {
  display: grid;
  justify-items: center;
  margin-bottom: clamp(2.5rem, 5vw, 4rem);
  text-align: center;
}

h1 {
  font-size: clamp(3rem, 10vw, 6rem);
  font-weight: 800;
  letter-spacing: -0.035em;
}

.words p {
  margin-top: 1.25rem;
  font-size: clamp(1.1rem, 2vw, 1.35rem);
}

.words p span {
  display: block;
}

.actions {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 0.75rem;
  margin-top: 2rem;
}

.games {
  margin-top: 6rem;
  scroll-margin-top: 2rem;
}

.games > p {
  margin-top: 0.75rem;
  max-width: 60ch;
}
</style>
