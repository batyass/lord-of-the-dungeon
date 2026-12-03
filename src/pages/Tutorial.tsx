import { ArrowLeft, ArrowRight, Play } from 'lucide-react'
import { useRef, useState } from 'react'

import { Button, ButtonLink } from '../components/Button'
import { Card, Container, Kbd, PageHeader, SectionTitle, Tag } from '../components/UI'
import { getRoster, IMAGES, tutorial } from '../content'
import { cx } from '../lib/cx'
import { useDocumentTitle } from '../lib/useDocumentTitle'

const firstRoster = [...getRoster(1, 'player'), ...getRoster(1, 'enemy')]

function Scene({ step }: { step: (typeof tutorial.steps)[number] }) {
  return (
    <div className="relative h-full min-h-[300px] w-full">
      <img src={IMAGES[step.art]} alt="" className="absolute inset-0 h-full w-full object-cover" />
      <div className="absolute inset-0 bg-gradient-to-t from-ink/70 via-ink/10 to-transparent" />
      <div className="absolute inset-x-0 bottom-0 flex flex-wrap items-center gap-2 p-5">
        {step.keys.length ? (
          step.keys.map((k) => (
            <Kbd key={k}>{k}</Kbd>
          ))
        ) : (
          <Tag tone="butter">{step.tip}</Tag>
        )}
      </div>
    </div>
  )
}

export function Tutorial() {
  useDocumentTitle(tutorial.title)
  const [i, setI] = useState(0)
  const steps = tutorial.steps
  const step = steps[i]
  const headRef = useRef<HTMLHeadingElement>(null)
  const go = (n: number) => {
    setI(n)
    requestAnimationFrame(() => headRef.current?.focus())
  }
  const last = i === steps.length - 1
  return (
    <Container>
      <PageHeader title={tutorial.title} intro={tutorial.intro} />
      <div className="grid items-stretch gap-6 lg:grid-cols-[1.25fr_1fr]">
        <div className="overflow-hidden rounded-[var(--radius-lg)] border-[3.5px] border-ink shadow-[var(--shadow-offset)]">
          <Scene key={step.title} step={step} />
        </div>
        <Card className="flex flex-col p-6 md:p-8">
          <p className="text-[0.875rem] font-extrabold text-graphite" aria-live="polite">
            {tutorial.stepLabel(i + 1, steps.length)}
          </p>
          <h2 ref={headRef} tabIndex={-1} className="mt-2 font-display text-[2.75rem] leading-[0.95] font-black focus:outline-none">
            {step.title}
          </h2>
          <p className="mt-4 text-[1.0625rem] leading-relaxed text-ink-2">{step.body}</p>
          <p className="mt-4">
            <Tag tone="butter">{step.tip}</Tag>
          </p>
          <div className="mt-auto pt-8">
            <ol className="mb-5 flex gap-2" aria-label="Steps">
              {steps.map((s, n) => (
                <li key={s.title}>
                  <button
                    type="button"
                    aria-label={`${tutorial.stepLabel(n + 1, steps.length)}: ${s.title}`}
                    aria-current={n === i ? 'step' : undefined}
                    onClick={() => go(n)}
                    className="round grid size-10 place-items-center rounded-full"
                  >
                    <span className={cx('round block size-3.5 rounded-full border-2 border-ink transition-colors', n === i ? 'bg-ink' : n < i ? 'bg-pencil' : 'bg-card')} />
                  </button>
                </li>
              ))}
            </ol>
            <div className="flex flex-wrap gap-3">
              <Button variant="paper" disabled={i === 0} onClick={() => go(i - 1)} icon={<ArrowLeft className="size-4" strokeWidth={3} />}>
                {tutorial.back}
              </Button>
              {last ? (
                <ButtonLink to="/play" icon={<Play className="size-4" strokeWidth={3} />}>
                  {tutorial.finish}
                </ButtonLink>
              ) : (
                <Button onClick={() => go(i + 1)}>
                  {tutorial.next}
                  <ArrowRight className="size-4" strokeWidth={3} />
                </Button>
              )}
            </div>
          </div>
        </Card>
      </div>

      <section className="mt-20">
        <SectionTitle>{tutorial.toolbox}</SectionTitle>
        <p className="mt-3 max-w-2xl text-graphite">{tutorial.toolboxNote}</p>
        <ul className="mt-8 grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {firstRoster.map((u) => (
            <li key={u.id}>
              <Card className="flex h-full gap-4 p-4">
                <div
                  className={`character-stage relative h-28 w-28 shrink-0 overflow-hidden rounded-[var(--radius-md)] border-2 border-ink ${
                    u.side === 'player' ? 'bg-butter' : 'bg-paper-2'
                  }`}
                >
                  <img
                    src={u.image}
                    alt=""
                    loading="lazy"
                    className="sprite-art absolute inset-0 h-full w-full object-contain p-2"
                  />
                </div>
                <div className="min-w-0 flex-1">
                  <div className="flex items-start justify-between gap-2">
                    <h3 className="font-display text-[1.25rem] leading-none font-black">{u.name}</h3>
                    <Tag tone={u.side === 'player' ? 'ink' : 'paper'}>{u.side === 'player' ? 'Ally' : 'Enemy'}</Tag>
                  </div>
                  <p className="mt-1 text-[0.75rem] font-extrabold text-graphite">{u.role}</p>
                  <p className="mt-2 line-clamp-3 text-[0.8125rem] leading-relaxed text-graphite">{u.note}</p>
                  <p className="mt-2 text-[0.75rem] font-extrabold text-graphite">
                    {u.cost} gold · {u.health} HP
                  </p>
                </div>
              </Card>
            </li>
          ))}
        </ul>
      </section>
    </Container>
  )
}
