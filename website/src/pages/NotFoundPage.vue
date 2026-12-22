<template>
  <section class="page missing">
    <h1>Page not found</h1>
    <p class="muted">This page does not exist. The games are all still there.</p>
    <RouterLink class="button primary" to="/#games">See all games</RouterLink>
  </section>
</template>

<style scoped>
.missing {
  padding-block: 20vh;
}

h1 {
  font-size: clamp(2.5rem, 7vw, 4.5rem);
}

p {
  margin-block: 1rem 2rem;
}
</style>
