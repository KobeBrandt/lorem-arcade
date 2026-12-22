import vue from '@vitejs/plugin-vue'
import { defineConfig } from 'vitest/config'
import { staticPages } from './scripts/static-pages.ts'

export default defineConfig({
  plugins: [vue(), staticPages()],
  test: { environment: 'jsdom' },
})
