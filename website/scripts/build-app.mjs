// Builds the Flutter app for the browser into public/app, where the site
// serves it at /app/.
import { spawnSync } from 'node:child_process'
import { existsSync, readdirSync, readFileSync, rmSync } from 'node:fs'
import path from 'node:path'

const repo = path.resolve(import.meta.dirname, '../..')
const output = path.resolve(import.meta.dirname, '../public/app')

const command =
  'flutter build web --release --no-web-resources-cdn --no-wasm-dry-run ' +
  '--base-href /app/ --output website/public/app'
const { status } = spawnSync(command, { cwd: repo, shell: true, stdio: 'inherit' })
if (status !== 0) process.exit(status ?? 1)

// Only the default CanvasKit renderer is used: drop the other renderers
// and the debug symbols, which make up much of the size.
const canvaskit = path.join(output, 'canvaskit')
if (existsSync(canvaskit)) {
  for (const file of readdirSync(canvaskit, { recursive: true })) {
    const name = path.basename(file)
    const unused = /^(skwasm|wimp|webparagraph)/.test(name) || name.endsWith('.symbols')
    if (unused) rmSync(path.join(canvaskit, file), { force: true, recursive: true })
  }
}

// A new Flutter version can ask for other font files than the ones in
// web/fonts; the app would then show empty boxes for symbols.
const app = readFileSync(path.join(output, 'main.dart.js'), 'utf8')
const missing = readdirSync(path.join(output, 'fonts'), { recursive: true })
  .map((file) => file.replaceAll('\\', '/'))
  .filter((file) => file.endsWith('.woff2') && !app.includes(path.basename(file)))
if (missing.length > 0) {
  console.error(`Flutter no longer uses these fonts, see web/fonts/README.md:\n${missing.join('\n')}`)
  process.exit(1)
}
