// Builds dist-game-host/: the Godot Web export with index.pck split into
// parts under GitHub Pages' 100 MB per-file limit (and under GitHub's 50 MB
// warning). The page fetches the parts in order and joins them into one Blob
// URL that the engine loads as its main pack, so the host never serves a
// 140 MB file and the loader needs no service worker.
import { createHash } from 'node:crypto'
import { copyFileSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const SRC = 'public/game'
const OUT = 'dist-game-host'
const PART_BYTES = 45 * 1024 * 1024

const COPY = [
  'index.js',
  'index.wasm',
  'index.png',
  'index.icon.png',
  'index.apple-touch-icon.png',
  'index.audio.worklet.js',
  'index.audio.position.worklet.js',
]

const pack = readFileSync(join(SRC, 'index.pck'))
if (pack.length === 0) throw new Error('index.pck is empty — export the Web build first')
// Part names never change but their bytes do, so the request carries a hash of
// the pack. A size alone is not enough: two exports of the same length are
// common (the pack is not reproducible), which serves a stale cached pack.
const packVersion = createHash('sha256').update(pack).digest('hex').slice(0, 12)

// Clear only generated files: dist-game-host/ is a git checkout of the Pages
// repository, so its .git (and README) must survive a rebuild.
mkdirSync(OUT, { recursive: true })
for (const name of readdirSync(OUT)) {
  if (name === '.git' || name === 'README.md') continue
  rmSync(join(OUT, name), { recursive: true, force: true })
}

const parts = []
for (let offset = 0, n = 1; offset < pack.length; offset += PART_BYTES, n += 1) {
  const name = `index.pck.part${n}`
  writeFileSync(join(OUT, name), pack.subarray(offset, offset + PART_BYTES))
  parts.push(name)
}

for (const file of COPY) copyFileSync(join(SRC, file), join(OUT, file))
writeFileSync(join(OUT, '.nojekyll'), '')

let html = readFileSync(join(SRC, 'index.html'), 'utf8')
const start = html.indexOf('engine.startGame({')
const endMarker = '}, displayFailureNotice);'
const end = html.indexOf(endMarker, start)
if (start < 0 || end < 0) throw new Error('Could not find the startGame() call in the exported index.html')

const loader = `// index.pck is split into parts. They are fetched in order and joined into
	// one Blob URL, which the engine loads as its main pack.
	const PACK_PARTS = ${JSON.stringify(parts)};
	// The parts are requested with a hash of the pack so a stale HTTP cache
	// never answers with the bytes of an earlier build.
	const PACK_VERSION = ${JSON.stringify(packVersion)};
	const PACK_BYTES = ${pack.length};

	const notify = (type, message) => {
		try {
			window.parent.postMessage({ type: type, message: message || '' }, '*');
		} catch (error) { /* not embedded */ }
	};

	const startEngine = (mainPack) => engine.startGame({
		'mainPack': mainPack,
		'onProgress': function (current, total) {
			if (current > 0 && total > 0) {
				statusProgress.value = current;
				statusProgress.max = total;
			} else {
				statusProgress.removeAttribute('value');
				statusProgress.removeAttribute('max');
			}
		},
	});

	async function packUrl() {
		let loaded = 0;
		const blobs = [];
		for (const part of PACK_PARTS) {
			const response = await fetch(part + '?v=' + PACK_VERSION);
			if (!response.ok) throw new Error('Could not fetch ' + part + ' (' + response.status + ')');
			const blob = await response.blob();
			loaded += blob.size;
			statusProgress.value = loaded;
			statusProgress.max = PACK_BYTES;
			blobs.push(blob);
		}
		return URL.createObjectURL(new Blob(blobs, { type: 'application/octet-stream' }));
	}

	// Earlier builds registered a service worker that answered index.pck with
	// the parts of that build, which made a newer engine load a stale pack.
	// Dropping any leftover registration keeps the page deterministic.
	if ('serviceWorker' in navigator) {
		navigator.serviceWorker.getRegistrations()
			.then((registrations) => registrations.map((registration) => registration.unregister()))
			.catch(() => {});
	}

	setStatusMode('progress');
	packUrl()
		.then((mainPack) => startEngine(mainPack))
		.then(() => {
			setStatusMode('hidden');
			notify('ltd:ready');
		}, (error) => {
			displayFailureNotice(error);
			notify('ltd:error', error && error.message ? error.message : String(error));
		});`

html = html.slice(0, start) + loader + html.slice(end + endMarker.length)
writeFileSync(join(OUT, 'index.html'), html)

const total = parts.reduce((sum, name) => sum + readFileSync(join(OUT, name)).length, 0)
console.log(`game host build: ${parts.length} pack parts, ${(total / 1048576).toFixed(1)} MB pack`)
for (const name of [...COPY, '.nojekyll', ...parts]) {
  const size = readFileSync(join(OUT, name)).length
  console.log(`  ${(size / 1048576).toFixed(1).padStart(6)} MB  ${name}`)
}
