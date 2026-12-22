import type { Game } from './types'

const files = import.meta.glob<string>('../assets/screenshots/*.webp', {
  eager: true,
  import: 'default',
})

export const screenshotSize = { width: 540, height: 1200 }

export function screenshotOf(game: Game): string {
  const url = files[`../assets/screenshots/${game.screenshot}.webp`]
  if (!url) throw new Error(`No screenshot for ${game.title}. Run "npm run images".`)
  return url
}
