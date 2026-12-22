<script setup lang="ts">
/** Icons in one style: 24 px, 2 px round strokes. */
const paths = {
  play: 'M8 5.5v13l10.5-6.5z',
  download: 'M12 4v11m-4.5-4.5L12 15l4.5-4.5M5 20h14',
  shuffle: 'M4 7h3c5 0 5 10 10 10h3m-3-3 3 3-3 3M4 17h3c1.6 0 2.7-1 3.6-2.4M13.4 9.4C14.3 8 15.4 7 17 7h3m-3-3 3 3-3 3',
  expand: 'M14 4h6v6m0-6-7 7M10 20H4v-6m0 6 7-7',
  previous: 'M15 5l-7 7 7 7',
  next: 'M9 5l7 7-7 7',
} as const

defineProps<{ name: keyof typeof paths }>()
</script>

<template>
  <svg
    width="22"
    height="22"
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    stroke-width="2"
    stroke-linecap="round"
    stroke-linejoin="round"
    aria-hidden="true"
  >
    <path :d="paths[name]" />
  </svg>
</template>
