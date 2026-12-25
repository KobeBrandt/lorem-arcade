import { existsSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { describe, expect, it } from 'vitest'
import { renderHead } from '../scripts/static-pages'
import { gamesIn, neighboursOf, pickSurprise, playUrl } from '../src/data/catalog'
import { games } from '../src/data/games'
import { siteUrl } from '../src/data/links'
import { metaFor, notFoundMeta, pages } from '../src/data/pages'

const repo = path.resolve(import.meta.dirname, '../..')
const hubSource = readFileSync(path.join(repo, 'lib/hub/hub_game.dart'), 'utf8')

/** Ids in the app's HubGame enum, up to the first secret game. */
function publicGameIds(): string[] {
  const list = hubSource.split('enum HubGame {')[1]?.split('/// Secret game')[0] ?? ''
  return [...list.matchAll(/^ {2}(\w+),/gm)].map((match) => match[1]!)
}

describe('games', () => {
  it('are the public games of the app, in the same order', () => {
    expect(games.map((game) => game.id)).toEqual(publicGameIds())
  })

  it('have the kind the app gives them', () => {
    for (const game of games) {
      const kind = hubSource.split(`HubGame.${game.id} `).pop()!.match(/HubCategory\.(\w+)/)![1]
      expect(game.category, game.id).toBe(kind)
    }
  })

  it('have a screenshot, rules and a unique address', () => {
    expect(new Set(games.map((game) => game.slug)).size).toBe(games.length)
    for (const game of games) {
      expect(existsSync(path.join(repo, `docs/screenshots/${game.screenshot}.png`)), game.id).toBe(true)
      expect(game.rules.length, game.id).toBeGreaterThan(0)
    }
  })
})

describe('privacy statement', () => {
  it('is the page the app links to', () => {
    const settings = readFileSync(path.join(repo, 'lib/ui/settings_screen.dart'), 'utf8')
    const link = settings.match(/privacyPolicyUrl = Uri\.parse\(\s*'([^']+)'/)?.[1]
    expect(link).toBe(`${siteUrl}/privacy`)
  })
})

describe('catalog', () => {
  it('filters by kind', () => {
    expect(gamesIn('all')).toHaveLength(games.length)
    expect(gamesIn('puzzle').every((game) => game.category === 'puzzle')).toBe(true)
  })

  it('wraps around at both ends', () => {
    expect(neighboursOf(games[0]!).previous).toBe(games.at(-1))
    expect(neighboursOf(games.at(-1)!).next).toBe(games[0])
  })

  it('picks a game from the pool, or none from an empty one', () => {
    expect(pickSurprise(games, () => 0)).toBe(games[0])
    expect(pickSurprise(games, () => 0.999)).toBe(games.at(-1))
    expect(pickSurprise([])).toBeUndefined()
  })

  it('opens the app on the game', () => {
    expect(playUrl(games[0]!)).toBe('/app/index.html?game=colorFlow')
  })
})

describe('pages', () => {
  it('finds a page with or without a slash at the end', () => {
    expect(metaFor('/privacy/').path).toBe('/privacy')
    expect(metaFor('/').path).toBe('/')
    expect(metaFor('/nope')).toBe(notFoundMeta)
    expect(pages).toHaveLength(games.length + 2)
  })

  it('writes an escaped title and description into the HTML', () => {
    const html = '<title>x</title><meta name="description" content="" />'
    const head = renderHead(html, { path: '/a', title: 'A & B', description: 'Say "hi"' })
    expect(head).toContain('<title>A &amp; B</title>')
    expect(head).toContain('content="Say &quot;hi&quot;"')
    expect(head).toContain('href="https://lorem-arcade.kbrandt.dev/a"')
  })
})
