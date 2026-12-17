# Lord of the Dungeon

Le Boss décide de sortir de son donjon pour étendre son territoire jusqu'au ciel.
Ainsi, les aventuriers puis les dieux envoient des troupes pour stopper son avancée.
Pour valider un niveau, le Boss doit repousser l'ensemble des vagues ennemies, qui
durent un certain temps sans que son donjon ne soit détruit (points de vie arrivant à 0).
Pour ce faire, il fait spawn des sbires attaquant les aventuriers et défendant le donjon.

Ce dépôt contient le projet Godot **et** le site qui le présente, avec le vrai jeu
jouable dans le navigateur.

## The site

A showcase site built on the *Look Out Below* indie-game template: a title screen,
a play page that hosts the Web export, a controls tutorial, a unit gallery and a
press kit.

```sh
bun install
bun run dev        # http://localhost:5366
bun run build      # dist/client + dist/indie_game/index.js
bun run typecheck
```

Pages: `/`, `/play`, `/tutorial`, `/units`, `/press`.

- `src/content.ts` holds every string and unit stat.
- `src/components/GameEmbed.tsx` mounts the exported build in an iframe, on demand.
- `src/pages/*` are the pages; `src/worker/index.ts` serves the static assets.
- The three level backdrops in `public/images/` are the game's own art, downscaled
  to JPEG.

## The playable web build

The game is exported from Godot 4.7 to `public/game/` and is **not committed**
(it is ~170 MB). Regenerate it after changing the game:

```sh
# needs the Godot 4.7.2 export templates installed
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . \
  --export-release "Web" public/game/index.html
```

`export_presets.cfg` defines the preset. Thread support is off so the build runs
on plain static hosting without COOP/COEP headers, and the project already uses
the `gl_compatibility` renderer for WebGL2.

## Where it is hosted

Both the site and the game build live on GitHub Pages, in two repositories:

| What | URL | Repository |
| --- | --- | --- |
| Showcase site | <https://batyass.github.io/lord-of-the-dungeon-site/> | `lord-of-the-dungeon-site` |
| Playable build | <https://batyass.github.io/lord-of-the-dungeon-game/index.html> | `lord-of-the-dungeon-game` |

The game needs its own repository because Godot's `index.pck` (~132 MB) is over
GitHub's 100 MB per-file limit and far over the 10 MiB per-file limit of the
site host, so it is split and streamed (see below). The site is a 1.6 MB static
build and could equally be deployed anywhere else.

The site reads that URL from `VITE_GAME_URL` (set in `.env`), which is the only
coupling between the two. `bun run build` then drops `dist/client/game`, so the
deployable site stays ~2 MB.

### Publishing the site

```sh
bun run site:host   # build for the project subpath, copy into dist-site/
```

The site is a GitHub Pages *project* site (`lord-of-the-dungeon-site`), served
from the `/lord-of-the-dungeon-site/` subpath, so the build uses that base path
(`VITE_BASE=/lord-of-the-dungeon-site/`, see `vite.config.ts`); the router picks
its basename up from `import.meta.env.BASE_URL`. `postbuild.mjs` also writes
`404.html` as a copy of the app shell, which is how deep links like `/play`
load. `dist-site/` is a git checkout of the `lord-of-the-dungeon-site`
repository — commit and push it to publish.

### Publishing the build

```sh
bun run game:host   # export first, then rebuild dist-game-host/ and push it
```

`scripts/build-game-host.mjs` copies the export, splits `index.pck` into parts
under 50 MB (GitHub's per-file limit), and patches `index.html`. The page
fetches the parts in order and joins them into one Blob URL the engine loads as
its main pack. The parts are requested with the pack size as a query string so
a stale HTTP cache cannot mix two builds, and the page unregisters the service
worker earlier builds used — that worker answered every `index.pck` request
with its own part list, which is how a newer engine ended up loading an older
pack. `dist-game-host/` is its own git checkout of the build repository —
commit and push it to publish.

Locally, `public/game/` is still the dev fallback used when `VITE_GAME_URL` is
empty.

## Controls

| Key | Action |
| --- | --- |
| `Q` `W` `E` | Select the top, middle or bottom lane |
| `1` `2` `3` | Summon a unit from the bar |
| `Space` | Meteor |

## License

Educational / Group Project (UTC IC06).
