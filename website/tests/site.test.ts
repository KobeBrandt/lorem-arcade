import { flushPromises, mount } from '@vue/test-utils'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createMemoryHistory } from 'vue-router'
import App from '../src/App.vue'
import GamePlayer from '../src/components/GamePlayer.vue'
import { SLOW_AFTER_MS } from '../src/composables/useAppFrame'
import { gameBySlug } from '../src/data/catalog'
import { games } from '../src/data/games'
import { makeRouter } from '../src/router'

const kings = gameBySlug('kings')!

function setWideScreen(matches: boolean) {
  vi.stubGlobal('matchMedia', () => ({ matches }))
}

async function open(path: string) {
  const router = makeRouter(createMemoryHistory())
  await router.push(path)
  const site = mount(App, { global: { plugins: [router] } })
  await flushPromises()
  return { site, router }
}

beforeEach(() => vi.stubGlobal('scrollTo', () => {}))
afterEach(() => {
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

describe('site', () => {
  it('shows every game and narrows them by kind', async () => {
    const { site } = await open('/')
    expect(site.findAll('.tile')).toHaveLength(games.length)
    await site.findAll('.chip')[3]!.trigger('click')
    expect(site.findAll('.tile')).toHaveLength(6)
    expect(site.findAll('.chip')[3]!.attributes('aria-pressed')).toBe('true')
  })

  it('opens a random game with Surprise me', async () => {
    const { site, router } = await open('/')
    await site.get('.controls .button').trigger('click')
    await vi.waitFor(() => expect(router.currentRoute.value.path).toMatch(/^\/games\//))
  })

  it.each([
    ['/games/kings', 'Kings', 'Kings · Lorem Arcade'],
    ['/privacy', 'Privacy statement', 'Privacy statement · Lorem Arcade'],
    ['/games/nope', 'Page not found', 'Page not found · Lorem Arcade'],
    ['/a/b', 'Page not found', 'Page not found · Lorem Arcade'],
  ])('shows %s', async (path, heading, title) => {
    const { site } = await open(path)
    expect(site.get('h1').text()).toBe(heading)
    expect(document.title).toBe(title)
  })
})

describe('player', () => {
  it('gets the full width of the page while playing', async () => {
    setWideScreen(true)
    const scrollIntoView = vi.fn()
    Element.prototype.scrollIntoView = scrollIntoView
    const { site } = await open('/games/kings')
    expect(site.get('.game').classes()).not.toContain('playing')
    await site.get('.poster a').trigger('click')
    await flushPromises()
    expect(site.get('.game').classes()).toContain('playing')
    expect(site.get('.game .player').classes()).toContain('playing')
    expect(scrollIntoView).toHaveBeenCalledOnce()
  })

  it('loads the game only after a click, and shows it once drawn', async () => {
    setWideScreen(true)
    const player = mount(GamePlayer, { props: { game: kings }, attachTo: document.body })
    expect(player.find('iframe').exists()).toBe(false)
    await player.get('.poster a').trigger('click')
    const frame = player.get('iframe')
    expect(frame.attributes('src')).toBe('/app/index.html?game=kings')
    expect(player.get('[role=status]').text()).toContain('Loading')

    await frame.trigger('load')
    frame.element.contentWindow!.dispatchEvent(new Event('flutter-first-frame'))
    await flushPromises()
    expect(player.find('.poster').exists()).toBe(false)
    player.unmount()
  })

  it('offers full screen when the game does not start', async () => {
    vi.useFakeTimers()
    setWideScreen(true)
    const player = mount(GamePlayer, { props: { game: kings } })
    await player.get('.poster a').trigger('click')
    await vi.advanceTimersByTimeAsync(SLOW_AFTER_MS)
    expect(player.get('[role=status] a').attributes('href')).toBe('/app/index.html?game=kings')
  })

  it('leaves the link alone on a phone', async () => {
    setWideScreen(false)
    const player = mount(GamePlayer, { props: { game: kings } })
    player.element.addEventListener('click', (event: Event) => event.preventDefault())
    await player.get('.poster a').trigger('click')
    expect(player.find('iframe').exists()).toBe(false)
  })
})
