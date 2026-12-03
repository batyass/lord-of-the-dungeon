import { Download } from 'lucide-react'

import { ButtonAnchor, ButtonLink } from '../components/Button'
import { Card, Container, Frame, PageHeader, SectionTitle } from '../components/UI'
import { Wordmark } from '../components/Wordmark'
import { IMAGES, press } from '../content'
import { useDocumentTitle } from '../lib/useDocumentTitle'

export function Press() {
  useDocumentTitle(press.title)
  return (
    <Container>
      <PageHeader title={press.title} intro={press.intro} />
      <div className="grid gap-10 lg:grid-cols-[320px_1fr]">
        <aside className="flex flex-col gap-6 lg:sticky lg:top-6 lg:self-start">
          <Card className="p-6">
            <h2 className="font-display text-[1.75rem] leading-none font-black">{press.factsTitle}</h2>
            <dl className="mt-4 flex flex-col divide-y-2 divide-ink/10">
              {press.facts.map((f) => (
                <div key={f.k} className="py-2.5">
                  <dt className="text-[0.8125rem] font-extrabold text-graphite">{f.k}</dt>
                  <dd className="font-bold">{f.v}</dd>
                </div>
              ))}
            </dl>
          </Card>
          <Card className="p-6">
            <h2 className="font-display text-[1.75rem] leading-none font-black">{press.contactTitle}</h2>
            <p className="mt-3 text-[0.9375rem] leading-relaxed text-graphite">{press.contactBody}</p>
            <ButtonLink to="/play" className="mt-5" size="sm">
              {press.backToPlay}
            </ButtonLink>
          </Card>
        </aside>
        <div className="flex min-w-0 flex-col gap-16">
          <section>
            <SectionTitle>{press.descriptionTitle}</SectionTitle>
            <div className="prose-doodle mt-4 max-w-2xl text-[1.0625rem] text-ink-2">
              {press.description.map((p) => (
                <p key={p}>{p}</p>
              ))}
            </div>
            <h3 className="mt-6 font-display text-[1.5rem] leading-none font-black">{press.featuresTitle}</h3>
            <ul className="mt-3 flex flex-col gap-2">
              {press.features.map((f) => (
                <li key={f} className="flex items-start gap-3 text-[1.0625rem] text-ink-2">
                  <span aria-hidden="true" className="round mt-2.5 block size-2 shrink-0 rounded-full bg-ink" />
                  {f}
                </li>
              ))}
            </ul>
          </section>

          <section>
            <SectionTitle>{press.mediaTitle}</SectionTitle>
            <p className="mt-3 text-graphite">{press.mediaNote}</p>
            <ul className="mt-6 grid gap-6 md:grid-cols-2">
              {press.media.map((m, i) => (
                <li key={m.title} className={i === 0 ? 'md:col-span-2' : ''}>
                  <Card className="overflow-hidden">
                    <img src={IMAGES[m.image]} alt={m.alt} loading="lazy" className="aspect-[16/9] w-full border-b-[2.5px] border-ink bg-white object-cover" />
                    <div className="flex items-center justify-between gap-3 p-4">
                      <span className="font-display text-[1.375rem] leading-none font-black">{m.title}</span>
                      <ButtonAnchor href={IMAGES[m.image]} download icon={<Download className="size-4" strokeWidth={2.75} />} aria-label={`${press.download} ${m.title}`}>
                        {press.download}
                      </ButtonAnchor>
                    </div>
                  </Card>
                </li>
              ))}
            </ul>
          </section>

          <section>
            <SectionTitle>{press.logoTitle}</SectionTitle>
            <p className="mt-3 text-graphite">{press.logoNote}</p>
            <div className="mt-6 grid gap-6 md:grid-cols-2">
              <Frame className="grid place-items-center rounded-[var(--radius-lg)] border-[3px] px-6 py-10 [--eye-white:var(--color-paper)]">
                <Wordmark as="div" follow={false} className="text-center text-[3rem] sm:text-[3.75rem]" />
              </Frame>
              <div className="grid place-items-center rounded-[var(--radius-lg)] border-[3px] border-ink bg-ink px-6 py-10 text-center [--eye-ink:#fff] [--eye-white:var(--color-ink)]">
                <Wordmark as="div" follow={false} className="text-[3rem] text-white sm:text-[3.75rem]" />
              </div>
            </div>
          </section>
        </div>
      </div>
    </Container>
  )
}
