import { existsSync } from 'node:fs'
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'
import type { Plugin } from 'vite'
import { siteUrl } from '../src/data/links.ts'
import { notFoundMeta, pages, type PageMeta } from '../src/data/pages.ts'

const escapeHtml = (text: string) =>
  text.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;')

/** Fills the title and description of [page] into the built [html]. */
export function renderHead(html: string, page: PageMeta): string {
  const title = escapeHtml(page.title)
  const description = escapeHtml(page.description)
  const tags = [
    `<meta name="description" content="${description}" />`,
    `<link rel="canonical" href="${siteUrl}${page.path}" />`,
    `<meta property="og:title" content="${title}" />`,
    `<meta property="og:description" content="${description}" />`,
  ]
  return html
    .replace(/<title>.*<\/title>/, () => `<title>${title}</title>`)
    .replace('<meta name="description" content="" />', () => tags.join('\n    '))
}

async function writePages(outDir: string) {
  const html = await readFile(path.join(outDir, 'index.html'), 'utf8')
  for (const page of pages) {
    const folder = path.join(outDir, page.path)
    await mkdir(folder, { recursive: true })
    await writeFile(path.join(folder, 'index.html'), renderHead(html, page))
  }
  await writeFile(path.join(outDir, '404.html'), renderHead(html, notFoundMeta))
}

/**
 * Writes an HTML file for every page, so links straight to a game work on
 * any static host without rewrite rules. Fails when the app is not built.
 */
export function staticPages(): Plugin {
  let outDir = ''
  return {
    name: 'static-pages',
    apply: 'build',
    configResolved(config) {
      outDir = path.resolve(config.root, config.build.outDir)
    },
    async closeBundle() {
      if (!existsSync(path.join(outDir, 'app/main.dart.js'))) {
        throw new Error('The playable app is missing. Run "npm run build:app" first.')
      }
      await writePages(outDir)
    },
  }
}
