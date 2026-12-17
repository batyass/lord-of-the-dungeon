// Copies the built site into dist-site/, the git checkout of the GitHub Pages
// project-site repository (lord-of-the-dungeon-site) that serves
// https://batyass.github.io/lord-of-the-dungeon-site/.
// Build with the Pages base first: `bun run site:host` does both steps.
import { copyFileSync, mkdirSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const DIST = new URL('../dist/client', import.meta.url).pathname
const OUT = new URL('../dist-site', import.meta.url).pathname

function copyTree(from, to) {
  for (const name of readdirSync(from)) {
    const source = join(from, name)
    const target = join(to, name)
    if (statSync(source).isDirectory()) {
      mkdirSync(target, { recursive: true })
      copyTree(source, target)
    } else {
      copyFileSync(source, target)
    }
  }
}

mkdirSync(OUT, { recursive: true })
for (const name of readdirSync(OUT)) {
  // dist-site/ is a git checkout of the Pages repository: keep its .git and README.
  if (name === '.git' || name === 'README.md') continue
  rmSync(join(OUT, name), { recursive: true, force: true })
}
copyTree(DIST, OUT)
// Pages runs Jekyll otherwise, which drops files starting with an underscore.
writeFileSync(join(OUT, '.nojekyll'), '')

console.log(`publish-site: copied dist/client → dist-site (${readdirSync(OUT).length} entries)`)
console.log('publish-site: commit and push dist-site to publish')
