export type Category = 'puzzle' | 'arcade' | 'strategy'

/** What a game has next to its levels. */
export type Extra = 'endless' | 'zen' | 'hints' | 'twoPlayers'

export interface Game {
  /** Id in the app (HubGame.id), used to open the game directly. */
  id: string
  slug: string
  title: string
  tagline: string
  category: Category
  /** File name in docs/screenshots, without extension. */
  screenshot: string
  /** Vertical position of the board in the screenshot, in percent. */
  boardPosition: number
  extras: readonly Extra[]
  /** One paragraph per entry. */
  rules: readonly string[]
}
