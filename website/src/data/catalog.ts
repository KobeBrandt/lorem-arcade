import { games } from './games'
import type { Category, Extra, Game } from './types'

export type Filter = Category | 'all'

export const filters: readonly { id: Filter; label: string }[] = [
  { id: 'all', label: 'All' },
  { id: 'puzzle', label: 'Puzzle' },
  { id: 'arcade', label: 'Arcade' },
  { id: 'strategy', label: 'Strategy' },
]

export const extraLabels: Record<Extra, string> = {
  endless: 'Endless mode',
  zen: 'Zen: no lives, no fail',
  hints: 'Undo and hints',
  twoPlayers: '2 players on one phone',
}

export const gamesIn = (filter: Filter): readonly Game[] =>
  filter === 'all' ? games : games.filter((game) => game.category === filter)

export const gameBySlug = (slug: string): Game | undefined =>
  games.find((game) => game.slug === slug)

/** The games before and after [game]; the list wraps around. */
export function neighboursOf(game: Game): { previous: Game; next: Game } {
  const index = games.indexOf(game)
  return {
    previous: games.at(index - 1) ?? game,
    next: games[(index + 1) % games.length] ?? game,
  }
}

/** A random game from [pool]. [random] returns a number from 0 up to 1. */
export const pickSurprise = (pool: readonly Game[], random = Math.random): Game | undefined =>
  pool[Math.floor(random() * pool.length)]

/** Address of the playable app with [game] opened. */
export const playUrl = (game: Game): string => `/app/index.html?game=${game.id}`
