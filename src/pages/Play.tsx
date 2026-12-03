import { ArrowRight, ClipboardList } from 'lucide-react'
import { Link } from 'react-router'

import { ButtonAnchor } from '../components/Button'
import { GameEmbed } from '../components/GameEmbed'
import { Card, Container, Kbd, PageHeader, Tag } from '../components/UI'
import { getRoster, levels, play, playtest, PLAYTEST_FORM_URL } from '../content'
import { useDocumentTitle } from '../lib/useDocumentTitle'

const levelOneRoster = getRoster(1, 'player')

export function Play() {
  useDocumentTitle(play.title)
  return (
    <Container>
      <PageHeader title={play.title} intro={play.intro}>
        <Tag tone="butter">Runs in this page</Tag>
      </PageHeader>
      <div className="grid gap-8 lg:grid-cols-[minmax(0,1fr)_320px]">
        <GameEmbed />
        <aside className="flex flex-col gap-5">
          <Card className="p-5">
            <Tag tone="butter" className="mb-3">
              2 min
            </Tag>
            <h2 className="font-display text-[1.5rem] leading-none font-black">{play.feedbackTitle}</h2>
            <p className="mt-2 text-[0.875rem] text-graphite">{play.feedbackBody}</p>
            <ButtonAnchor
              href={PLAYTEST_FORM_URL}
              target="_blank"
              rel="noopener noreferrer"
              size="sm"
              className="mt-4"
              icon={<ClipboardList className="size-4" strokeWidth={2.75} />}
            >
              {playtest.cta}
            </ButtonAnchor>
            <p className="mt-2 text-[0.75rem] text-graphite">{playtest.note}</p>
          </Card>

          <Card className="p-5">
            <h2 className="font-display text-[1.5rem] leading-none font-black">{play.controlsTitle}</h2>
            <p className="mt-3 flex flex-wrap items-center gap-1.5 text-[0.9375rem] text-ink-2">
              <Kbd>Q</Kbd>
              <Kbd>W</Kbd>
              <Kbd>E</Kbd> lane
            </p>
            <p className="mt-2 flex flex-wrap items-center gap-1.5 text-[0.9375rem] text-ink-2">
              <Kbd>1</Kbd>
              <Kbd>2</Kbd>
              <Kbd>3</Kbd> summon, <Kbd>Space</Kbd> meteor
            </p>
            <p className="mt-3 text-[0.875rem] text-graphite">{play.controlsNote}</p>
          </Card>
        </aside>
      </div>

      <div className="mt-8 grid gap-5 lg:grid-cols-[minmax(0,1fr)_320px]">
        <Card className="p-5">
          <h2 className="font-display text-[1.5rem] leading-none font-black">{play.rosterTitle}</h2>
          <ul className="mt-3 flex flex-col divide-y-2 divide-ink/10 sm:grid sm:grid-cols-3 sm:gap-x-6 sm:divide-y-0">
            {levelOneRoster.map((u) => (
              <li key={u.id} className="flex items-center justify-between gap-3 py-2 sm:py-1">
                <span className="flex min-w-0 items-center gap-2.5">
                  <span className="character-stage relative h-10 w-10 shrink-0 overflow-hidden rounded-[10px] border-2 border-ink bg-butter">
                    <img
                      src={u.image}
                      alt=""
                      loading="lazy"
                      className="sprite-art absolute inset-0 h-full w-full object-contain p-0.5"
                    />
                  </span>
                  <span className="min-w-0">
                    <span className="block text-[0.9375rem] font-extrabold">{u.name}</span>
                    <span className="text-[0.8125rem] text-graphite">{u.role}</span>
                  </span>
                </span>
                <span className="shrink-0 text-[0.8125rem] font-extrabold text-graphite">{u.cost} g</span>
              </li>
            ))}
          </ul>
          <p className="mt-3 text-[0.75rem] leading-relaxed text-graphite">{play.rosterNote}</p>
          <Link to="/units" className="ink-link mt-3 inline-flex items-center gap-1 text-[0.875rem] font-extrabold">
            All characters <ArrowRight className="size-3.5" strokeWidth={3} />
          </Link>
        </Card>

        <Card className="p-5">
          <h2 className="font-display text-[1.5rem] leading-none font-black">{play.levelsTitle}</h2>
          <p className="mt-2 text-[0.875rem] text-graphite">{play.levelsBody}</p>
          <ol className="mt-3 flex flex-col gap-1.5">
            {levels.map((l, i) => (
              <li key={l.name} className="flex items-baseline gap-2 text-[0.9375rem] font-bold">
                <span className="font-display text-[1.125rem] font-black text-graphite">{i + 1}</span>
                {l.name}
              </li>
            ))}
          </ol>
        </Card>
      </div>
    </Container>
  )
}
