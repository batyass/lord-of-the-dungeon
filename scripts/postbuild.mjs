// Strips files the Sites uploader refuses (hidden files and source maps) from
// the build output, and drops the local Godot export: the game is hosted
// separately (VITE_GAME_URL), so the deployed site stays a few megabytes.
import { copyFileSync, existsSync, readdirSync, readFileSync, rmSync, statSync } from 'node:fs'
import { join } from 'node:path'

function clean(dir) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name)
    if (name.startsWith('.') || name.endsWith('.map')) {
      rmSync(path, { recursive: true, force: true })
      continue
    }
    if (statSync(path).isDirectory()) clean(path)
  }
}

/** VITE_GAME_URL from the environment, .env.production or .env (Vite loads these, a node script does not). */
function gameUrl() {
  if (process.env.VITE_GAME_URL) return process.env.VITE_GAME_URL
  for (const file of ['.env.production', '.env']) {
    if (!existsSync(file)) continue
    for (const line of readFileSync(file, 'utf8').split('\n')) {
      const match = line.match(/^\s*VITE_GAME_URL\s*=\s*(.+?)\s*$/)
      if (match) return match[1].replace(/^["']|["']$/g, '')
    }
  }
  return ''
}

clean(new URL('../dist', import.meta.url).pathname)

// GitHub Pages answers unknown paths with 404.html, so a copy of the app shell
// there lets /play, /units, /devlog/... load instead of a bare 404.
const shell = new URL('../dist/client/index.html', import.meta.url).pathname
if (existsSync(shell)) copyFileSync(shell, new URL('../dist/client/404.html', import.meta.url).pathname)

const game = new URL('../dist/client/game', import.meta.url).pathname
if (existsSync(game)) {
  if (!gameUrl()) {
    console.warn('postbuild: VITE_GAME_URL is not set, but dist/client/game was removed — set it in .env')
  }
  rmSync(game, { recursive: true, force: true })
  console.log('postbuild: removed dist/client/game (the game is hosted at VITE_GAME_URL)')
}
