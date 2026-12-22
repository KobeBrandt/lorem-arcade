import { games } from './games.ts'

/** Title and description of one page, for the browser and search engines. */
export interface PageMeta {
  path: string
  title: string
  description: string
}

const siteName = 'Lorem Arcade'

export const homeMeta: PageMeta = {
  path: '/',
  title: `${siteName}: ${games.length} small games, no ads`,
  description: `${games.length} small puzzle and arcade games for Android and the browser. No ads, no accounts, nothing to buy.`,
}

export const privacyMeta: PageMeta = {
  path: '/privacy',
  title: `Privacy statement · ${siteName}`,
  description: `What ${siteName} stores and where: your progress stays on your own device.`,
}

export const notFoundMeta: PageMeta = {
  path: '/404',
  title: `Page not found · ${siteName}`,
  description: 'This page does not exist.',
}

const gamePages = games.map((game) => ({
  path: `/games/${game.slug}`,
  title: `${game.title} · ${siteName}`,
  description: game.tagline,
}))

/** Every page that exists. */
export const pages: readonly PageMeta[] = [homeMeta, privacyMeta, ...gamePages]

export const metaFor = (path: string): PageMeta =>
  pages.find((page) => page.path === (path.replace(/\/+$/, '') || '/')) ?? notFoundMeta
