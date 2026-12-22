import { createRouter, type RouterHistory, type RouteRecordRaw } from 'vue-router'
import { gameBySlug } from './data/catalog'
import { metaFor } from './data/pages'
import HomePage from './pages/HomePage.vue'

const NotFoundPage = () => import('./pages/NotFoundPage.vue')

const routes: RouteRecordRaw[] = [
  { path: '/', component: HomePage },
  { path: '/privacy', component: () => import('./pages/PrivacyPage.vue') },
  {
    path: '/games/:slug',
    component: () => import('./pages/GamePage.vue'),
    props: (route) => ({ game: gameBySlug(String(route.params.slug)) }),
    beforeEnter: (to) =>
      gameBySlug(String(to.params.slug))
        ? true
        : { name: 'not-found', params: { path: to.path.slice(1).split('/') } },
  },
  { path: '/:path(.*)*', name: 'not-found', component: NotFoundPage },
]

function updateHead(path: string) {
  const { title, description } = metaFor(path)
  document.title = title
  document.querySelector('meta[name="description"]')?.setAttribute('content', description)
}

export function makeRouter(history: RouterHistory) {
  const router = createRouter({
    history,
    routes,
    scrollBehavior: (to, _from, saved) => saved ?? (to.hash ? { el: to.hash } : { top: 0 }),
  })
  router.afterEach((to) => updateHead(to.path))
  return router
}
