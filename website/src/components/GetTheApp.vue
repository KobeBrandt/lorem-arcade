<script setup lang="ts">
import { downloadUrl, repositoryUrl } from '../data/links'
import AppIcon from './AppIcon.vue'
</script>

<template>
  <section id="download" class="page get" aria-labelledby="get-title">
    <h2 id="get-title">Take it with you</h2>
    <p class="muted">
      The Android app works offline and does not even ask for internet access. It needs Android 7.0 or
      newer. Download the APK and open it on your phone; you may need to allow installs from your
      browser or file manager.
    </p>
    <div class="actions">
      <a class="button primary" :href="downloadUrl"><AppIcon name="download" /> Download for Android</a>
      <a class="button" :href="repositoryUrl">View the source</a>
    </div>
  </section>
</template>

<style scoped>
.get {
  margin-top: 8rem;
  padding: clamp(2rem, 6vw, 4.5rem);
  border: 1px solid var(--glass-border);
  border-radius: var(--radius-card);
  background: linear-gradient(var(--glass-fill), var(--glass-fill-low));
}

p {
  margin-top: 1rem;
  max-width: 60ch;
  font-size: 1.1rem;
}

.actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  margin-top: 2rem;
}
</style>
