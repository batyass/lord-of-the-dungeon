import { ArrowRight, Coins, Flame, Swords } from 'lucide-react'
import { Link } from 'react-router'

import { ButtonAnchor, ButtonLink } from '../components/Button'
import { DevlogCard } from '../components/DevlogCard'
import { Card, Container, Frame, SectionTitle, Tag } from '../components/UI'
import { Wordmark } from '../components/Wordmark'
import { brand, devlog, featuredUnits, home, IMAGES, levels, PLAYTEST_FORM_URL, playtest } from '../content'
import { useDocumentTitle } from '../lib/useDocumentTitle'

const FEATURE_ICONS = {
  lanes: Swords,
  gold: Coins,
  meteor: Flame,
} as const

function TitleScreen() {
  return (
    <Container className="max-w-[1320px]">
      <Frame>
        <div className="grid min-h-[600px] md:min-h-[660px] md:grid-cols-[1.08fr_1fr]">
          <div className="relative z-10 flex flex-col justify-center px-6 py-12 md:px-10 md:py-16">
            <Tag tone="butter" className="mb-6 w-fit">
              {home.badge}
            </Tag>
            <Wordmark className="text-[4rem] sm:text-[5rem] md:text-[5.75rem] lg:text-[6.5rem]" />
            <p className="mt-6 max-w-[32rem] text-[1.0625rem] leading-snug font-semibold text-ink-2 md:text-[1.1875rem]">{brand.tagline}</p>
            <div className="mt-8 flex flex-wrap items-center gap-4">
              <ButtonLink to="/play" size="lg">
                {home.start}
              </ButtonLink>
              <ButtonLink to="/tutorial" variant="paper" size="lg">
                {home.tutorial}
              </ButtonLink>
            </div>
            <p className="mt-6 text-[0.8125rem] font-bold text-graphite">
              {brand.releaseLine} · {brand.studio}
            </p>
          </div>
          <div className="relative min-h-[260px] border-t-[4px] border-ink md:border-t-0 md:border-l-[4px]">
            <img
              src={IMAGES.hell}
              alt="The dungeon's lava gate in the underworld, facing a glowing blue portal across a stone stage."
              className="absolute inset-0 h-full w-full object-cover"
            />
            <span className="absolute bottom-4 left-4 rounded-full border-2 border-ink bg-card px-3 py-1 text-[0.75rem] font-extrabold">
              Level 1 · The Underworld
            </span>
          </div>
        </div>
      </Frame>
    </Container>
  )
}

export function Home() {
  useDocumentTitle()
  return (
    <>
      <TitleScreen />

      <Container className="mt-16 md:mt-20">
        <div className="grid gap-6 md:grid-cols-3">
          {home.features.map((f) => {
            const Icon = FEATURE_ICONS[f.icon as keyof typeof FEATURE_ICONS]
            return (
              <Card key={f.title} className="p-6 md:p-7">
                <span aria-hidden="true" className="round mb-5 inline-grid size-12 place-items-center rounded-full border-[2.5px] border-ink bg-paper">
                  <Icon className="size-6" strokeWidth={2.75} />
                </span>
                <h2 className="font-display text-[1.875rem] leading-none font-black">{f.title}</h2>
                <p className="mt-3 leading-relaxed text-graphite">{f.body}</p>
              </Card>
            )
          })}
        </div>
      </Container>

      <Container className="mt-16 md:mt-20">
        <div className="mb-8 flex flex-col gap-4 md:flex-row md:items-end md:justify-between">
          <div className="max-w-2xl">
            <SectionTitle>{home.levelsTitle}</SectionTitle>
            <p className="mt-3 leading-relaxed text-graphite">{home.levelsBody}</p>
          </div>
          <ButtonLink to="/play" variant="paper" icon={<ArrowRight className="size-4" strokeWidth={3} />}>
            {home.levelsCta}
          </ButtonLink>
        </div>
        <ul className="grid gap-6 md:grid-cols-3">
          {levels.map((l) => (
            <li key={l.name}>
              <Card interactive className="h-full overflow-hidden">
                <img src={IMAGES[l.image]} alt="" loading="lazy" className="aspect-[3/2] w-full border-b-[2.5px] border-ink object-cover" />
                <div className="p-5">
                  <div className="flex items-center gap-2">
                    <Tag tone="ink">{l.chapter}</Tag>
                    <span className="text-[0.8125rem] font-extrabold text-graphite">{l.army}</span>
                  </div>
                  <h3 className="mt-3 font-display text-[1.75rem] leading-none font-black">{l.name}</h3>
                  <p className="mt-2 leading-relaxed text-graphite">{l.note}</p>
                </div>
              </Card>
            </li>
          ))}
        </ul>
      </Container>

      <Container className="mt-16 md:mt-20">
        <div className="flex flex-col gap-5 md:flex-row md:items-end md:justify-between">
          <div className="max-w-2xl">
            <SectionTitle>{home.unitsTitle}</SectionTitle>
            <p className="mt-3 leading-relaxed text-graphite">{home.unitsBody}</p>
          </div>
          <ButtonLink to="/units" variant="paper" icon={<ArrowRight className="size-4" strokeWidth={3} />}>
            {home.unitsCta}
          </ButtonLink>
        </div>
        <ul className="mt-8 grid gap-5 sm:grid-cols-2 lg:grid-cols-3">
          {featuredUnits.map((u) => (
            <li key={u.id}>
              <Link
                to={`/units#${u.id}`}
                className="group block h-full rounded-[var(--radius-lg)] focus-visible:outline-3 focus-visible:outline-offset-3 focus-visible:outline-ink"
              >
                <Card interactive className="flex h-full flex-col overflow-hidden">
                  <div className={`character-stage relative aspect-[4/3] border-b-[2.5px] border-ink ${u.side === 'player' ? 'bg-butter' : 'bg-paper-2'}`}>
                    <Tag className="absolute top-4 left-4" tone={u.side === 'player' ? 'ink' : 'paper'}>
                      {u.side === 'player' ? 'Your army' : 'Enemy'}
                    </Tag>
                    <span className="absolute top-4 right-4 rounded-full border-2 border-ink/20 bg-card/90 px-2 py-0.5 text-[0.6875rem] font-extrabold">
                      {u.levels.length > 1 ? `L${u.levels[0]}-${u.levels[u.levels.length - 1]}` : `L${u.levels[0]}`}
                    </span>
                    <div className="absolute inset-0 flex items-end justify-center p-6 pt-12">
                      <img
                        src={u.image}
                        alt=""
                        loading="lazy"
                        className="sprite-art h-full w-full object-contain drop-shadow-[0_10px_0_rgba(17,17,17,0.1)]"
                      />
                    </div>
                  </div>
                  <div className="flex flex-1 flex-col p-5">
                    <div className="flex items-start justify-between gap-3">
                      <h3 className="font-display text-[1.65rem] leading-none font-black">{u.name}</h3>
                      <span className="shrink-0 text-[0.8125rem] font-extrabold text-graphite">{u.cost} g</span>
                    </div>
                    <p className="mt-1 text-[0.8125rem] font-extrabold text-graphite">{u.role}</p>
                    <p className="mt-3 line-clamp-3 leading-relaxed text-graphite">{u.note}</p>
                    <span className="mt-auto inline-flex items-center gap-1.5 pt-4 text-[0.8125rem] font-extrabold text-ink">
                      Read character <ArrowRight className="size-3.5 transition-transform group-hover:translate-x-0.5" strokeWidth={3} />
                    </span>
                  </div>
                </Card>
              </Link>
            </li>
          ))}
        </ul>
      </Container>

      <Container className="mt-16 md:mt-20">
        <div className="mb-8 flex items-end justify-between gap-4">
          <SectionTitle>{home.devlogTitle}</SectionTitle>
          <Link to="/devlog" className="ink-link inline-flex h-10 items-center font-extrabold">
            {home.devlogCta}
          </Link>
        </div>
        <div className="grid gap-6 md:grid-cols-3">
          {devlog.posts.slice(0, 3).map((p) => (
            <DevlogCard key={p.slug} post={p} />
          ))}
        </div>
      </Container>

      <Container className="mt-16 md:mt-20">
        <div className="relative overflow-hidden rounded-[var(--radius-frame)] bg-ink px-6 py-12 text-center text-white md:px-12 md:py-16">
          <h2 className="font-display text-[2.5rem] leading-none font-black uppercase md:text-[3.5rem]">{home.ctaTitle}</h2>
          <p className="mx-auto mt-4 max-w-xl text-white/80">{home.ctaBody}</p>
          <div className="mt-8 flex flex-wrap justify-center gap-4">
            <ButtonLink to="/play" variant="paper" size="lg">
              {home.start}
            </ButtonLink>
            <ButtonLink to="/press" variant="ghost" size="lg" className="text-white hover:bg-white/10">
              {home.ctaPress}
            </ButtonLink>
            <ButtonAnchor
              href={PLAYTEST_FORM_URL}
              target="_blank"
              rel="noopener noreferrer"
              variant="ghost"
              size="lg"
              className="text-white hover:bg-white/10"
            >
              {playtest.label}
            </ButtonAnchor>
          </div>
        </div>
      </Container>
    </>
  )
}
