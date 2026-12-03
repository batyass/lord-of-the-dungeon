// Builds dist-game-host/: the Godot Web export with index.pck split into
// parts under GitHub Pages' 100 MB per-file limit (and under GitHub's 50 MB
// warning). A tiny service worker streams the parts back as one file when the
// engine asks for index.pck, so the loader needs no in-memory stitching.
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

const worker = `// Streams the split game pack as a single index.pck response. The page falls
// back to a Blob URL when a service worker is unavailable (for example in a
// third-party iframe where the browser blocks registration).
const PARTS = ${JSON.stringify(parts)};
const PACK_BYTES = ${pack.length};

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('fetch', (event) => {
	const url = new URL(event.request.url);
	if (event.request.method !== 'GET' || url.origin !== self.location.origin || !url.pathname.endsWith('/index.pck')) {
		return;
	}
	event.respondWith(streamPack());
});

async function streamPack() {
	const responses = await Promise.all(PARTS.map((part) => fetch(part, { cache: 'force-cache' })));
	const failed = responses.find((response) => !response.ok);
	if (failed) {
		return new Response('Could not load the game pack: ' + failed.status, {
			status: 502,
			headers: { 'Content-Type': 'text/plain' },
		});
	}
	const bodies = responses.map((response) => response.body);
	const stream = new ReadableStream({
		start(controller) {
			let sent = 0;
			const pump = (index) => {
				if (index >= bodies.length) {
					controller.close();
					return;
				}
				const reader = bodies[index].getReader();
				const read = () => reader.read().then(({ done, value }) => {
					if (done) {
						pump(index + 1);
						return;
					}
					sent += value.length;
					controller.enqueue(value);
					read();
				}).catch((error) => controller.error(error));
				read();
			};
			pump(0);
		},
	});
	return new Response(stream, {
		headers: {
			'Content-Type': 'application/octet-stream',
			'Content-Length': String(PACK_BYTES),
		},
	});
}
`
writeFileSync(join(OUT, 'sw.js'), worker)

let html = readFileSync(join(SRC, 'index.html'), 'utf8')
const start = html.indexOf('engine.startGame({')
const endMarker = '}, displayFailureNotice);'
const end = html.indexOf(endMarker, start)
if (start < 0 || end < 0) throw new Error('Could not find the startGame() call in the exported index.html')

const loader = `// index.pck is split into parts. Preferred path: sw.js streams them back as
	// one file. Fallback (for browsers that block service workers in a
	// third-party iframe): join the parts into a Blob URL the engine can fetch.
	const PACK_PARTS = ${JSON.stringify(parts)};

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
		}).then(() => {
			setStatusMode('hidden');
			notify('ltd:ready');
		}, (error) => {
			displayFailureNotice(error);
			notify('ltd:error', error && error.message ? error.message : String(error));
		});

	async function streamedPack() {
		if (!('serviceWorker' in navigator)) return false;
		try {
			await navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' });
			await navigator.serviceWorker.ready;
			if (!navigator.serviceWorker.controller) {
				await new Promise((resolve) => {
					navigator.serviceWorker.addEventListener('controllerchange', resolve, { once: true });
					setTimeout(resolve, 2500);
				});
			}
			return !!navigator.serviceWorker.controller;
		} catch (error) {
			return false;
		}
	}

	async function blobPack() {
		const blobs = await Promise.all(PACK_PARTS.map(async (part) => {
			const response = await fetch(part);
			if (!response.ok) throw new Error('Could not fetch ' + part + ' (' + response.status + ')');
			return response.blob();
		}));
		return URL.createObjectURL(new Blob(blobs, { type: 'application/octet-stream' }));
	}

	setStatusMode('progress');
	streamedPack()
		.then((streamed) => (streamed ? 'index.pck' : blobPack()))
		.then((mainPack) => startEngine(mainPack))
		.catch((error) => {
			displayFailureNotice(error);
			notify('ltd:error', error && error.message ? error.message : String(error));
		});`

html = html.slice(0, start) + loader + html.slice(end + endMarker.length)
writeFileSync(join(OUT, 'index.html'), html)

const total = parts.reduce((sum, name) => sum + readFileSync(join(OUT, name)).length, 0)
console.log(`game host build: ${parts.length} pack parts, ${(total / 1048576).toFixed(1)} MB pack`)
for (const name of [...COPY, 'sw.js', '.nojekyll', ...parts]) {
  const size = readFileSync(join(OUT, name)).length
  console.log(`  ${(size / 1048576).toFixed(1).padStart(6)} MB  ${name}`)
}
