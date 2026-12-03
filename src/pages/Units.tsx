import { Play } from 'lucide-react'
import { useState } from 'react'

import { ButtonLink } from '../components/Button'
import { Card, Container, PageHeader, Tag } from '../components/UI'
import { getRoster, IMAGES, levels, rosterByLevel, unitsPage as copy, type RosterSide, type Unit } from '../content'
import { cx } from '../lib/cx'
import { useDocumentTitle } from '../lib/useDocumentTitle'

function levelFromHash(): number {
  if (typeof window === 'undefined') return 1
  const id = decodeURIComponent(window.location.hash.replace(/^#/, ''))
  if (!id) return 1
  for (const [level, roster] of Object.entries(rosterByLevel)) {
    if (roster.player.includes(id) || roster.enemy.includes(id)) return Number(level)
  }
  return 1
}

function levelLabel(unit: Unit): string {
  return unit.levels.length > 1 ? `Levels ${unit.levels.join(' & ')}` : `Level ${unit.levels[0]}`
}

function Stat({ label, value }: { label: string; value: string | number }) {
  return (
    <div>
      <dt className="text-[0.6875rem] font-extrabold uppercase tracking-[0.1em] text-graphite">{label}</dt>
      <dd className="mt-1 font-display text-[1.35rem] leading-none font-black tabular-nums">{value}</dd>
    </div>
  )
}

function CharacterRow({ unit, side, index }: { unit: Unit; side: RosterSide; index: number }) {
  const flip = index % 2 === 1
  return (
    <li id={unit.id} className="scroll-mt-28">
      <Card className="overflow-hidden">
        <article className={cx('grid', flip ? 'md:grid-cols-[minmax(0,1fr)_280px]' : 'md:grid-cols-[280px_minmax(0,1fr)]')}>
          <div
            className={cx(
              'character-stage relative min-h-[240px] overflow-hidden border-b-[2.5px] border-ink md:border-b-0',
              flip ? 'md:order-2 md:border-l-[2.5px]' : 'md:border-r-[2.5px]',
              side === 'player' ? 'bg-butter' : 'bg-paper-2',
            )}
          >
            <span
              aria-hidden="true"
              className="pointer-events-none absolute bottom-1 left-3 font-display text-[4.5rem] leading-none font-black text-ink/10"
            >
              {String(index + 1).padStart(2, '0')}
            </span>
            <Tag className="absolute top-4 left-4" tone={side === 'player' ? 'ink' : 'paper'}>
              {side === 'player' ? 'Your army' : 'Enemy'}
            </Tag>
            <div className="absolute inset-0 flex items-end justify-center p-7 pt-14 md:p-9 md:pt-16">
              <img
                src={unit.image}
                alt={`${unit.name} in-game attack sprite`}
                loading="lazy"
                className="sprite-art h-full w-full object-contain drop-shadow-[0_12px_0_rgba(17,17,17,0.12)]"
              />
            </div>
          </div>

          <div className={cx('flex flex-col p-5 md:p-7', flip && 'md:order-1')}>
            <div className="grid grid-cols-[minmax(0,1fr)_auto] items-start gap-3">
              <div className="min-w-0">
                <p className="text-[0.6875rem] font-extrabold uppercase tracking-[0.15em] text-graphite">
                  {unit.ranged ? copy.ranged : copy.melee} · {levelLabel(unit)}
                </p>
                <h3 className="mt-1 font-display text-[1.8rem] leading-[0.95] font-black sm:text-[2.35rem]">{unit.name}</h3>
                <p className="mt-1 text-[0.9375rem] font-extrabold text-graphite">{unit.role}</p>
              </div>
              <div className="round shrink-0 rounded-[var(--radius-md)] border-2 border-ink bg-paper px-3 py-2 text-center">
                <span className="block font-display text-[1.75rem] leading-none font-black tabular-nums">{unit.cost}</span>
                <span className="mt-0.5 block text-[0.625rem] font-extrabold uppercase tracking-[0.14em] text-graphite">{copy.cost}</span>
              </div>
            </div>

            <p className="mt-4 leading-relaxed text-ink-2">{unit.note}</p>
            <p className="mt-2 text-[0.9375rem] leading-relaxed text-graphite">
              <span className="font-extrabold text-ink">Battle plan. </span>
              {unit.tactics}
            </p>

            <div className="mt-4 flex flex-wrap gap-2">
              <Tag tone="butter">{unit.ability}</Tag>
            </div>

            <dl className="mt-5 grid grid-cols-2 gap-3 border-t-2 border-ink/10 pt-4 sm:grid-cols-4 sm:gap-2">
              <Stat label={copy.health} value={unit.health} />
              <Stat label={copy.damage} value={unit.damage} />
              <Stat label={copy.cooldown} value={unit.cooldown} />
              <Stat label={copy.armor} value={unit.armor} />
            </dl>
          </div>
        </article>
      </Card>
    </li>
  )
}

function RosterGroup({ level, side, title }: { level: number; side: RosterSide; title: string }) {
  const roster = getRoster(level, side)
  return (
    <section className="mt-10" aria-labelledby={`roster-${side}`}>
      <div className="flex flex-wrap items-center justify-between gap-3 border-b-2 border-ink/12 pb-3">
        <div className="flex items-center gap-3">
          <span
            aria-hidden="true"
            className={cx(
              'round inline-grid size-9 place-items-center rounded-full border-2 border-ink font-display text-[1rem] font-black',
              side === 'player' ? 'bg-butter' : 'bg-ink text-white',
            )}
          >
            {roster.length}
          </span>
          <h2 id={`roster-${side}`} className="font-display text-[1.8rem] leading-none font-black">
            {title}
          </h2>
        </div>
        <p className="text-[0.75rem] font-extrabold uppercase tracking-[0.12em] text-graphite">
          Level {level} · {roster.length} characters
        </p>
      </div>
      <ul className="mt-4 flex flex-col gap-4">
        {roster.map((unit, index) => (
          <CharacterRow key={unit.id} unit={unit} side={side} index={index} />
        ))}
      </ul>
    </section>
  )
}

export function Units() {
  useDocumentTitle(copy.title)
  const [level, setLevel] = useState(levelFromHash)
  const activeLevel = levels[level - 1] ?? levels[0]

  return (
    <Container>
      <PageHeader title={copy.title} intro={copy.intro}>
        <ButtonLink to="/play" variant="paper">
          {copy.play}
        </ButtonLink>
      </PageHeader>

      <div className="grid gap-3 sm:grid-cols-3" role="group" aria-label="Choose a level roster">
        {levels.map((l, index) => {
          const value = index + 1
          const active = value === level
          return (
            <button
              key={l.name}
              type="button"
              aria-pressed={active}
              onClick={() => setLevel(value)}
              className={cx(
                'group relative min-h-[120px] overflow-hidden rounded-[var(--radius-lg)] border-[3px] text-left transition-[transform,border-color,box-shadow] duration-[var(--duration-base)] ease-[var(--ease-out-soft)]',
                active ? 'border-ink shadow-[var(--shadow-offset)]' : 'border-ink/20 hover:-translate-y-0.5 hover:border-ink/50',
              )}
            >
              <img
                src={IMAGES[l.image]}
                alt=""
                className={cx(
                  'absolute inset-0 h-full w-full object-cover transition-transform duration-500 group-hover:scale-[1.04]',
                  active ? '' : 'opacity-70',
                )}
              />
              <div className="absolute inset-0 bg-gradient-to-t from-ink via-ink/55 to-ink/10" />
              <div className="relative flex h-full min-h-[120px] flex-col justify-end p-4">
                <span className="text-[0.625rem] font-extrabold uppercase tracking-[0.16em] text-white/65">{l.chapter}</span>
                <span className="font-display text-[1.5rem] leading-none font-black text-white">{l.name}</span>
                <span className="mt-1 text-[0.75rem] font-bold text-white/75">{l.army}</span>
              </div>
              {active && (
                <span className="round absolute top-3 right-3 rounded-full border-2 border-white/80 bg-butter px-2 py-0.5 text-[0.625rem] font-extrabold uppercase tracking-wide text-ink">
                  Viewing
                </span>
              )}
            </button>
          )
        })}
      </div>

      <div className="mt-8 flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="text-[0.6875rem] font-extrabold uppercase tracking-[0.16em] text-graphite">Level {level} roster</p>
          <h2 className="mt-1 font-display text-[2rem] leading-none font-black">{activeLevel.name}</h2>
        </div>
        <p className="max-w-md text-[0.875rem] leading-relaxed font-bold text-graphite">{copy.levelNote}</p>
      </div>

      <RosterGroup level={level} side="player" title={copy.allies} />
      <RosterGroup level={level} side="enemy" title={copy.enemies} />

      <section className="mt-12 overflow-hidden rounded-[var(--radius-frame)] border-[3px] border-ink bg-ink p-6 text-white md:p-8">
        <div className="flex flex-col gap-6 md:flex-row md:items-center md:justify-between">
          <div className="max-w-2xl">
            <h2 className="font-display text-[2rem] leading-none font-black md:text-[2.5rem]">{copy.ctaTitle}</h2>
            <p className="mt-3 leading-relaxed text-white/75">{copy.ctaBody}</p>
          </div>
          <div className="flex flex-wrap gap-3">
            <ButtonLink to="/play" variant="paper" icon={<Play className="size-4" strokeWidth={3} />}>
              {copy.ctaPlay}
            </ButtonLink>
            <ButtonLink to="/tutorial" variant="ghost" className="text-white hover:bg-white/10">
              {copy.ctaTutorial}
            </ButtonLink>
          </div>
        </div>
      </section>
    </Container>
  )
}
