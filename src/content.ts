// Every string, image and piece of data on the site lives here.
// The facts, unit names and stats come from the game project itself.

/** The Godot Web export (~180 MB) is hosted on a large-file host, not bundled
 * with this site. `VITE_GAME_URL` points at it in production; local dev falls
 * back to the export in public/game. See README.md. */
const asset = (path: string) => `${import.meta.env.BASE_URL}${path}`

export const GAME_URL = import.meta.env.VITE_GAME_URL || asset('game/index.html')

/** The cinematic intro (title cards + music, 36 s, 16:9). It plays in the game
 * frame while the build loads behind it, so the download hides inside it. */
export const INTRO_VIDEO = asset('intro.mp4')

/** Every image is routed through this map. The three level backdrops are the
 * real in-game art, downscaled to JPEG for the web. Paths go through BASE_URL
 * so they also resolve when the site is served from a subpath (GitHub Pages). */
export const IMAGES = {
  hell: asset('images/level-hell.jpg'),
  earth: asset('images/level-earth.jpg'),
  sky: asset('images/level-sky.jpg'),
} as const

export const brand = {
  name: 'Lord of the Dungeon',
  studio: 'UTC IC06 · team project',
  tagline: 'The Boss has left the dungeon. He is taking the sky next, and everything above it wants him dead.',
  short: 'A lane tug-of-war: hold three lanes with summoned minions and outlast the armies the heavens send.',
  releaseLine: 'Playable in your browser, no download',
  footerCredit: 'A student project from UTC IC06',
  footerFont: 'Set in Cinzel',
  builtWith: 'Built with Godot 4.7 and exported to WebAssembly',
}

export const nav = [
  { to: '/play', label: 'Play' },
  { to: '/tutorial', label: 'How to play' },
  { to: '/units', label: 'Characters' },
  { to: '/devlog', label: 'Devlog' },
  { to: '/press', label: 'Press kit' },
] as const

/** Google Form used to collect playtest feedback. */
export const PLAYTEST_FORM_URL = 'https://forms.gle/JaVbdAx5svVMfuud7'

export const footerLinks = [
  { to: '/play', label: 'Play the build' },
  { to: '/tutorial', label: 'How to play' },
  { to: '/units', label: 'Characters' },
  { to: '/devlog', label: 'Devlog' },
  { to: '/press', label: 'Press kit' },
] as const

export const playtest = {
  label: 'Playtest survey',
  title: 'Tell us what broke',
  body: 'Two minutes, a handful of questions. Everything you liked, everything that felt unfair, and anything that crashed.',
  cta: 'Open the survey',
  note: 'Opens a Google Form in a new tab.',
}

export const home = {
  start: 'Play in browser',
  tutorial: 'How to play',
  badge: 'Web build · Godot 4.7',
  features: [
    {
      icon: 'lanes',
      title: 'Three lanes, one dungeon',
      body: 'Every minion walks straight down its lane. Pick a lane with Q, W or E and send exactly what that lane needs.',
    },
    {
      icon: 'gold',
      title: 'Gold decides the fight',
      body: 'Your dungeon earns gold every second, and every kill pays a bounty. Cheap eyes stall a push; a magma worm ends it.',
    },
    {
      icon: 'meteor',
      title: 'One meteor, one crater',
      body: 'The spell has a cooldown and no aim assist. Wait for the enemy to clump, then press space and watch the lane clear.',
    },
  ],
  levelsTitle: 'Choose your battlefield',
  levelsBody: 'The Boss climbs out of hell, through the surface and into the celestial realm. Each level escalates the army you face and the art you fight in front of.',
  levelsCta: 'Play the build',
  unitsTitle: 'Meet the cast',
  unitsBody: 'Three levels, seventeen characters, and a different trio in your HUD each time. Every one has a job, a cost, and a reason the other side should be worried.',
  unitsCta: 'See all 17 characters',
  devlogTitle: 'From the dungeon',
  devlogCta: 'Read the devlog',
  ctaTitle: 'Take the crown',
  ctaBody: 'Three levels, three waves each, one dungeon that has to survive all of it. The whole game runs in this page.',
  ctaPress: 'Press kit',
}

export const levels = [
  {
    name: 'The Underworld',
    chapter: 'Level 1',
    army: 'Infernal army',
    image: 'hell' as const,
    note: 'The lava gate. First crusaders, first mistakes. Learn what a lane costs.',
  },
  {
    name: 'The Surface',
    chapter: 'Level 2',
    army: 'Kingdom of the sun',
    image: 'earth' as const,
    note: 'Crystal walls and a siege camp. Armoured knights, then archers behind them.',
  },
  {
    name: 'The Celestial Realm',
    chapter: 'Level 3',
    army: 'Citadel of the skies',
    image: 'sky' as const,
    note: 'Marble over clouds. The gods have had enough, and their portal hits back.',
  },
]

export type Unit = {
  id: string
  name: string
  side: 'player' | 'enemy'
  levels: number[]
  role: string
  note: string
  tactics: string
  ability: string
  cost: number
  health: number
  damage: number
  armor: number
  cooldown: string
  ranged?: boolean
  image: string
}

export type RosterSide = Unit['side']

const characterArt = (id: string) => asset(`images/characters/${id}.png`)

export const units: Unit[] = [
  {
    id: 'demonic-eye',
    name: 'Demonic Eye',
    side: 'player',
    levels: [1],
    role: 'Chaff',
    note: 'Cheap, disposable, endless. Three of them will stall a lane for long enough to buy something that matters.',
    tactics: 'Lead a lane with two eyes before committing anything real. They do not win the fight; they make the enemy stop long enough for a skeleton to arrive.',
    ability: '20-gold chaff',
    cost: 20,
    health: 75,
    damage: 16,
    armor: 0,
    cooldown: '1.5 s',
    image: characterArt('demonic-eye'),
  },
  {
    id: 'skeleton',
    name: 'Skeleton Warrior',
    side: 'player',
    levels: [1],
    role: 'Line infantry',
    note: 'The spine of every push. Trades well into early crusaders and does not mind dying for a lane.',
    tactics: 'The default second wave. Put them behind whatever is already holding the lane, not in front of a huntress who can shoot over the line.',
    ability: 'Armor 2',
    cost: 50,
    health: 150,
    damage: 28,
    armor: 2,
    cooldown: '2.5 s',
    image: characterArt('skeleton'),
  },
  {
    id: 'magma-worm',
    name: 'Magma Worm',
    side: 'player',
    levels: [1],
    role: 'Bruiser',
    note: 'Four hundred health and no hurry. It walks through archers and takes a wave with it.',
    tactics: 'Spend it on the lane with the archer. The worm can eat the shots while the rest of the line closes; it is too slow to chase anything that runs.',
    ability: '400 health',
    cost: 120,
    health: 400,
    damage: 55,
    armor: 5,
    cooldown: '5 s',
    image: characterArt('magma-worm'),
  },
  {
    id: 'crusader-knight',
    name: 'Crusader Knight',
    side: 'enemy',
    levels: [1],
    role: 'Line infantry',
    note: 'What the surface sends first. Slow, armoured, and strong enough to punish an empty lane.',
    tactics: 'Do not ignore a lone knight. It is slow, but it only has to reach the gate once; an eye and a skeleton is cheaper than a repair.',
    ability: 'Armor 2',
    cost: 40,
    health: 130,
    damage: 22,
    armor: 2,
    cooldown: '2 s',
    image: characterArt('crusader-knight'),
  },
  {
    id: 'royal-huntress',
    name: 'Royal Huntress',
    side: 'enemy',
    levels: [1],
    role: 'Ranged',
    note: 'Shoots from behind the line, so the line has to die first. Close the distance or lose the lane for free.',
    tactics: 'She stays behind the knight and fires over it. Kill the line first or send something with enough health to walk through the arrows.',
    ability: '260 range',
    cost: 65,
    health: 80,
    damage: 25,
    armor: 0,
    cooldown: '3 s',
    ranged: true,
    image: characterArt('royal-huntress'),
  },
  {
    id: 'conqueror-king',
    name: 'Conqueror King',
    side: 'enemy',
    levels: [1, 2],
    role: 'Boss unit',
    note: 'The most expensive thing in the roster. Unhurried, heavily armoured, very hard to remove from a lane.',
    tactics: 'When he appears, including his return in level 2, stop spreading gold and put everything into his lane. A meteor plus a worm or alpha is the clean answer.',
    ability: 'Boss · 500 health',
    cost: 220,
    health: 500,
    damage: 65,
    armor: 6,
    cooldown: '8 s',
    image: characterArt('conqueror-king'),
  },
  {
    id: 'cursed-werewolf',
    name: 'Cursed Werewolf',
    side: 'player',
    levels: [2],
    role: 'Pack runner',
    note: 'The cheapest wolf in the pack. It does not have the health to solo a lane, but three of them arrive before the enemy finishes one swing.',
    tactics: 'Open with two or three and keep them moving. The pack is there to make the frost wolf\u2019s arrival the real problem.',
    ability: 'Fast pack',
    cost: 30,
    health: 95,
    damage: 18,
    armor: 0,
    cooldown: '1.4 s',
    image: characterArt('cursed-werewolf'),
  },
  {
    id: 'frost-werewolf',
    name: 'Frost Werewolf',
    side: 'player',
    levels: [2],
    role: 'Line hunter',
    note: 'The middle of the pack. Enough health to eat a pyromancer\u2019s first burn and enough damage to chew through a Sunforged Knight.',
    tactics: 'Send it in behind the cursed wolves. It is the unit that turns a pile of cheap bodies into a push that reaches the back line.',
    ability: 'Armor 2',
    cost: 65,
    health: 210,
    damage: 34,
    armor: 2,
    cooldown: '2.4 s',
    image: characterArt('frost-werewolf'),
  },
  {
    id: 'bloodfang-werewolf',
    name: 'Bloodfang Werewolf',
    side: 'player',
    levels: [2],
    role: 'Alpha bruiser',
    note: 'The alpha and the level\u2019s wrecking ball. It trades speed for raw health and hits hard enough to end a lane on its own.',
    tactics: 'Save it for the second half of the wave, after the knight has used its heal and the pyromancer is exposed. Do not lead with it into a full line.',
    ability: '420 health',
    cost: 135,
    health: 420,
    damage: 52,
    armor: 4,
    cooldown: '4.5 s',
    image: characterArt('bloodfang-werewolf'),
  },
  {
    id: 'sunforged-knight',
    name: 'Sunforged Knight',
    side: 'enemy',
    levels: [2],
    role: 'Support knight',
    note: 'A support knight that heals the line instead of charging. Its value is not its sword; it is the extra ten health on every ally in range.',
    tactics: 'Reach it before the pack does. Every heal cycle it survives adds up to a second wave of health, and the wolves cannot out-sustain it forever.',
    ability: 'Heals 10 / 2.5 s',
    cost: 55,
    health: 170,
    damage: 29,
    armor: 3,
    cooldown: '2 s',
    image: characterArt('sunforged-knight'),
  },
  {
    id: 'pyromancer',
    name: 'Pyromancer',
    side: 'enemy',
    levels: [2],
    role: 'Ranged',
    note: 'The burn is the point. Its fire ignores armor, so a tanky wolf formation is exactly what it wants to see.',
    tactics: 'Spread the pack or commit the alpha early. Leaving the pyromancer behind the knight means the whole lane keeps losing health after every shot.',
    ability: 'Burn · 4 dmg/s',
    cost: 75,
    health: 100,
    damage: 33,
    armor: 1,
    cooldown: '3 s',
    ranged: true,
    image: characterArt('pyromancer'),
  },
  {
    id: 'demon-overlord',
    name: 'Demon Overlord',
    side: 'player',
    levels: [3],
    role: 'Infernal duelist',
    note: 'The level 3 bruiser. It is priced like a mid-tier unit and hits like a boss, with a blade that reaches further than its body suggests.',
    tactics: 'Pair it with the sentinel so it is not the first target. Once the paladin is pinned, the overlord is the damage that ends the line.',
    ability: 'Heavy blade',
    cost: 50,
    health: 185,
    damage: 32,
    armor: 1,
    cooldown: '2 s',
    image: characterArt('demon-overlord'),
  },
  {
    id: 'gorgon-seer',
    name: 'Gorgon Seer',
    side: 'player',
    levels: [3],
    role: 'Ranged caster',
    note: 'A ranged caster whose gaze petrifies on every shot. The pause is brief, but it cancels swings and lets the front line hit first.',
    tactics: 'Keep her behind the sentinel and let her chip. She is not a duellist; her value is the half-second the enemy loses every time she fires.',
    ability: 'Petrify 0.35 s',
    cost: 95,
    health: 140,
    damage: 36,
    armor: 1,
    cooldown: '3.5 s',
    ranged: true,
    image: characterArt('gorgon-seer'),
  },
  {
    id: 'gorgon-sentinel',
    name: 'Gorgon Sentinel',
    side: 'player',
    levels: [3],
    role: 'Petrifying tank',
    note: 'The wall of the level 3 army: 560 health, heavy armor, and a petrifying gaze on every hit.',
    tactics: 'Lead with it into the paladin or Medusa. It absorbs the first cooldowns and freezes the target long enough for the overlord and seer to close.',
    ability: 'Petrify 0.3 s',
    cost: 160,
    health: 560,
    damage: 64,
    armor: 6,
    cooldown: '6 s',
    image: characterArt('gorgon-sentinel'),
  },
  {
    id: 'celestial-paladin',
    name: 'Celestial Paladin',
    side: 'enemy',
    levels: [3],
    role: 'Shield wall',
    note: 'The celestial shield wall. High armor and a tower shield make cheap hits bounce; it exists to keep the back line alive.',
    tactics: 'Do not feed eyes into it. Use the sentinel\u2019s heavy hits or the seer\u2019s petrify to break the line, then bring the overlord through.',
    ability: 'Armor 4',
    cost: 70,
    health: 170,
    damage: 30,
    armor: 4,
    cooldown: '2 s',
    image: characterArt('celestial-paladin'),
  },
  {
    id: 'storm-oracle',
    name: 'Storm Oracle',
    side: 'enemy',
    levels: [3],
    role: 'Long-range caster',
    note: 'The longest reach in the game. She stands behind the paladin and keeps the lane under fire from outside most retaliation.',
    tactics: 'Close with the overlord once the paladin is down, or spend the meteor on the back line. Chasing her with one wolf is a donation.',
    ability: '270 range',
    cost: 85,
    health: 105,
    damage: 35,
    armor: 1,
    cooldown: '3.2 s',
    ranged: true,
    image: characterArt('storm-oracle'),
  },
  {
    id: 'medusa',
    name: 'Medusa',
    side: 'enemy',
    levels: [3],
    role: 'Celestial Warden · Final boss',
    note: 'The final boss: a ranged warden with a long petrify and enough health to survive the first plan you bring.',
    tactics: 'Her gaze locks one target at a time, so split the approach. The meteor is for the paladin line; save the sentinel and overlord for her.',
    ability: 'Boss · petrify 1.3 s',
    cost: 240,
    health: 550,
    damage: 66,
    armor: 6,
    cooldown: '8 s',
    ranged: true,
    image: characterArt('medusa'),
  },
]

/** The roster actually used by UnitRosters in the game, grouped by level. */
export const rosterByLevel: Record<number, Record<RosterSide, string[]>> = {
  1: {
    player: ['demonic-eye', 'skeleton', 'magma-worm'],
    enemy: ['crusader-knight', 'royal-huntress', 'conqueror-king'],
  },
  2: {
    player: ['cursed-werewolf', 'frost-werewolf', 'bloodfang-werewolf'],
    enemy: ['sunforged-knight', 'pyromancer', 'conqueror-king'],
  },
  3: {
    player: ['demon-overlord', 'gorgon-seer', 'gorgon-sentinel'],
    enemy: ['celestial-paladin', 'storm-oracle', 'medusa'],
  },
}

export function getRoster(level: number, side: RosterSide): Unit[] {
  return (rosterByLevel[level]?.[side] ?? [])
    .map((id) => units.find((unit) => unit.id === id))
    .filter((unit): unit is Unit => unit !== undefined)
}

const FEATURED_IDS = ['demonic-eye', 'crusader-knight', 'frost-werewolf', 'pyromancer', 'gorgon-seer', 'medusa']

export const featuredUnits: Unit[] = FEATURED_IDS.map((id) => units.find((unit) => unit.id === id)).filter(
  (unit): unit is Unit => unit !== undefined,
)

export const unitsPage = {
  title: 'Characters',
  intro: 'Every level swaps the roster. Pick a level to meet the three allies and three enemies you will fight beside and against, with the real in-game art, stats and a battle plan for each.',
  allies: 'Your army',
  enemies: 'The enemy',
  levelNote: 'The HUD swaps to a new trio when the level changes. The enemy roster changes with it.',
  cost: 'Gold',
  health: 'Health',
  damage: 'Damage',
  cooldown: 'Cooldown',
  armor: 'Armor',
  ranged: 'Ranged',
  melee: 'Melee',
  ability: 'Special',
  play: 'Play the build',
  ctaTitle: 'Put them in a lane',
  ctaBody: 'The first level is for learning. The second asks for a pack. The third asks for a plan.',
  ctaPlay: 'Play the build',
  ctaTutorial: 'Read the controls',
}

export const play = {
  title: 'Play',
  intro: 'The real build, exported from Godot and running in your browser. Three lanes, three waves, no account.',
  load: 'Load the game',
  loadBody: 'It is a full game build, not a prototype: the first load fetches about 170 MB of WebAssembly and game data.',
  loading: 'Summoning the dungeon…',
  introTitle: 'Lord of the Dungeon',
  introNote: 'The build is loading behind the intro.',
  skipIntro: 'Skip intro',
  loaded: 'Game running',
  reload: 'Restart build',
  fullscreen: 'Full screen',
  open: 'Open in its own tab',
  controlsTitle: 'Controls',
  controlsKeys: 'Q W E pick a lane · 1 2 3 summon · Space meteor',
  rosterTitle: 'Level 1 roster',
  rosterNote: 'Your three-card HUD changes on levels 2 and 3. The full cast is on the characters page.',
  levelsTitle: 'The run',
  levelsBody: 'Each level is three escalating waves. Break the enemy portal before your dungeon reaches zero.',
  sizeNote: 'A large build: give the first load a moment on a slow connection.',
  feedbackTitle: 'Playtest feedback',
  feedbackBody: 'Played a run? The survey is how the team finds out which lane, unit or wave needs work.',
}

export const tutorial = {
  title: 'How to play',
  intro: 'Four things to know before the first crusader reaches your gate.',
  steps: [
    {
      title: 'Pick a lane',
      body: 'The battlefield is three horizontal lanes. Q, W and E choose the top, middle and bottom one. Anything you summon walks down the lane you have selected.',
      tip: 'Q · W · E to pick a lane',
      art: 'hell' as const,
      keys: ['Q', 'W', 'E'],
    },
    {
      title: 'Spend the gold',
      body: 'Your dungeon earns gold on a timer and every kill pays a bounty. Keys 1, 2 and 3 summon from your unit bar; each has a gold cost and a cooldown, so the decision is which lane can afford to wait.',
      tip: 'Kills pay you back',
      art: 'earth' as const,
      keys: ['1', '2', '3'],
    },
    {
      title: 'Compose, do not spam',
      body: 'Eyes are there to make the enemy stop walking. Skeletons win the trade. Magma worms break archer lines. If a lane is losing and you cannot fix it, let it fall and take another.',
      tip: 'Cheap units buy time, heavy units buy ground',
      art: 'sky' as const,
      keys: [],
    },
    {
      title: 'Outlast three waves',
      body: 'Your dungeon holds 2,500 health and the enemy portal holds the same. Survive the level\u2019s three waves, then destroy the portal. Space calls a meteor on the enemy clump on a cooldown.',
      tip: 'Space for the meteor',
      art: 'hell' as const,
      keys: ['Space'],
    },
  ],
  next: 'Next',
  back: 'Back',
  finish: 'Play it now',
  stepLabel: (i: number, n: number) => `Step ${i} of ${n}`,
  toolbox: 'Your first roster',
  toolboxNote: 'The level 1 roster, ally and enemy, and what each one is actually for.'
}

export type DevlogPost = {
  slug: string
  title: string
  date: string
  tag: 'Art' | 'Design' | 'Tech' | 'News'
  image: keyof typeof IMAGES
  excerpt: string
  body: Array<{ h?: string; p?: string; list?: string[] }>
}

export const devlog: { title: string; intro: string; all: string; empty: string; back: string; readMore: string; posts: DevlogPost[] } = {
  title: 'Devlog',
  intro: 'Notes from a student team building a lane tug-of-war in Godot.',
  all: 'All posts',
  empty: 'No posts with that tag yet.',
  back: 'All posts',
  readMore: 'Read post',
  posts: [
    {
      slug: 'the-build-runs-in-the-browser',
      title: 'The build now runs in your browser',
      date: '2026-11-18',
      tag: 'News',
      image: 'hell',
      excerpt: 'Same project, same scenes, exported to WebAssembly. No download, no launcher, no installer.',
      body: [
        { p: 'This site hosts the real game, not a video. The Godot project exports a Web build (HTML, a 38 MB WebAssembly engine and a pack with every scene, sprite and audio file) and the play page loads it in a frame.' },
        { h: 'Single-threaded on purpose' },
        { p: 'The threaded web export needs cross-origin isolation headers (COOP and COEP) on the host, which a plain static site usually cannot set. So the export preset disables thread support, which costs a little audio latency and nothing else we noticed.' },
        { p: 'The renderer is already gl_compatibility in project.godot, so the browser build gets WebGL2 rather than a Forward+ path it cannot run.' },
        { h: 'What is still desktop-only' },
        { list: ['The layout is designed for 1280 × 720, so the build scales to fit rather than reflowing.', 'The controls are keyboard only; there is no touch input layer yet.', 'Quit does nothing sensible in a tab, which is fine.'] },
      ],
    },
    {
      slug: 'why-three-lanes',
      title: 'Why three lanes and not one',
      date: '2026-10-30',
      tag: 'Design',
      image: 'earth',
      excerpt: 'A single lane makes every match a number. Three lanes make every match a decision.',
      body: [
        { p: 'The first prototype had one lane and two buttons: summon a cheap unit, summon an expensive one. It worked, and it was boring within a minute, because the correct move was always to spend everything as soon as you could.' },
        { h: 'Lanes create a cost to ignoring something' },
        { p: 'Three lanes mean four things to think about at once: your gold, your selected lane, the lane you are not looking at, and the wave timer. We scale and dim the back lanes so the camera tells you which fight matters without a minimap.' },
        { p: 'Enemy units choose their lane by threat rather than at random: they reinforce their most advanced push, or answer whatever you just committed. That small rule is the reason a lane can suddenly become the whole game.' },
        { h: 'Waves, not a clock' },
        { p: 'Each level runs three waves, each with its own composition and subtitle, capped at eight live enemies so the screen stays readable. When a wave clears, the next one starts with a title card rather than a timer you have to watch.' },
      ],
    },
    {
      slug: 'drawing-three-heavens',
      title: 'Drawing three heavens you can read at a glance',
      date: '2026-09-25',
      tag: 'Art',
      image: 'sky',
      excerpt: 'Lava, grass, marble. Each level gets one dominant colour so a glance at the screen tells you where you are.',
      body: [
        { p: 'Every battlefield is one painted backdrop with two bases placed on top. We kept the composition identical across the three levels: your gate on the left, the enemy portal on the right, one flat stage in the middle for the lane fight.' },
        { h: 'One palette per level' },
        { list: ['The Underworld is orange and violet: lava in the foreground, a cold portal at the far end.', 'The Surface is green and gold: crystal walls against a sunset siege camp.', 'The Celestial Realm is marble and pink cloud, with a purple rift where your gate should be.'] },
        { p: 'Because the stage stays flat and empty, the units and their health bars are the only thing moving in the middle of the frame. That is what makes three lanes legible on a 1280-pixel-wide screen.' },
      ],
    },
  ],
}

export const press = {
  title: 'Press kit',
  intro: 'Facts, screenshots and the logo for Lord of the Dungeon. This is a student project, so use any of it freely.',
  factsTitle: 'Fact sheet',
  facts: [
    { k: 'Developer', v: 'UTC IC06 team project' },
    { k: 'Engine', v: 'Godot 4.7 · GDScript' },
    { k: 'Platform', v: 'Web browser (WebAssembly)' },
    { k: 'Release', v: 'Playable now, in this site' },
    { k: 'Price', v: 'Free' },
    { k: 'Players', v: 'Single player' },
    { k: 'Levels', v: '3 levels · 3 waves each' },
  ],
  descriptionTitle: 'Description',
  description: [
    'Lord of the Dungeon is a 2D lane tug-of-war. The Boss decides his dungeon is too small and climbs out to take the sky, so adventurers, then knights, then gods send armies up the lanes to stop him.',
    'You command the underworld: pick one of three lanes, spend gold on minions, and keep 2,500 points of dungeon standing through three waves. Kill enough of them, and the enemy portal is yours to break.',
  ],
  featuresTitle: 'Features',
  features: [
    'Three-lane tug-of-war with a selectable lane',
    'Seventeen characters across three level rosters, from a 20-gold eye to a 240-gold Medusa',
    'Gold economy: passive income, unit costs and kill bounties',
    'One meteor spell on a cooldown',
    'Three hand-painted battlefields and three escalating waves each',
    'Runs in the browser with no install, exported from the Godot project',
  ],
  mediaTitle: 'Screenshots',
  mediaNote: 'The three battlefields, in the order you play them. Right-click to save, or use the download link.',
  media: [
    { image: 'hell' as const, title: 'The Underworld', alt: 'A lava gate and a burning castle on the left, a glowing blue portal on the right, and a stone stage between them.' },
    { image: 'earth' as const, title: 'The Surface', alt: 'A crystal-walled castle and a wooden bridge at sunset, facing a golden lion banner fortress across a stone road.' },
    { image: 'sky' as const, title: 'The Celestial Realm', alt: 'A marble terrace above pink clouds, with a purple rift on the left and a golden temple on the right.' },
  ],
  download: 'Download',
  logoTitle: 'Logo',
  logoNote: 'The stacked wordmark, on paper and reversed on ink.',
  contactTitle: 'About the project',
  contactBody: 'Lord of the Dungeon is an educational group project (UTC IC06). The repository holds the Godot project and this site; the play page is built from the same source.',
  backToPlay: 'Play the build',
}

export const notFound = {
  title: 'Nothing down here',
  body: 'This page fell out of the dungeon. The gate is still on the left.',
  home: 'Back to the dungeon',
  play: 'Play instead',
}
