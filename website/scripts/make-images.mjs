// Makes the site's images from the app's own screenshots and icon, so
// there is one source for both. Runs before `dev`, `test` and `build`.
import { mkdir, readdir } from 'node:fs/promises'
import path from 'node:path'
import sharp from 'sharp'

const repo = path.resolve(import.meta.dirname, '../..')
const site = path.resolve(import.meta.dirname, '..')
const source = path.join(repo, 'docs/screenshots')
const target = path.join(site, 'src/assets/screenshots')
const icon = path.join(repo, 'assets/icon/icon.png')
const iconTarget = path.join(site, 'public')

const SCREENSHOT = { width: 540, height: 1200 }
const ICONS = { 'favicon.png': 48, 'icon-192.png': 192 }
// The site has its own list of games, so it does not show the hub.
const SKIPPED = new Set(['hub.png'])

async function makeScreenshot(file) {
  const output = path.join(target, `${path.parse(file).name}.webp`)
  await sharp(path.join(source, file)).resize(SCREENSHOT).webp({ quality: 82 }).toFile(output)
}

await mkdir(target, { recursive: true })
await mkdir(iconTarget, { recursive: true })
const files = (await readdir(source)).filter((file) => file.endsWith('.png') && !SKIPPED.has(file))
await Promise.all(files.map(makeScreenshot))
await Promise.all(
  Object.entries(ICONS).map(([name, size]) =>
    sharp(icon).resize(size, size).png().toFile(path.join(iconTarget, name)),
  ),
)
console.log(`Made ${files.length} screenshots.`)
