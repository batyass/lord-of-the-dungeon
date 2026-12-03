import { Link } from 'react-router'

import { brand, footerLinks, PLAYTEST_FORM_URL, playtest } from '../content'
import { Container } from './UI'
import { Logo } from './Wordmark'

export function Footer() {
  return (
    <footer className="mt-24 border-t-[3px] border-ink bg-paper">
      <Container className="flex flex-col gap-8 py-12 md:flex-row md:items-start md:justify-between">
        <div className="max-w-sm">
          <Logo />
          <p className="mt-3 text-graphite">{brand.short}</p>
          <p className="mt-4 text-[0.875rem] font-extrabold text-graphite">{brand.builtWith}.</p>
        </div>
        <nav aria-label="Footer" className="grid grid-cols-2 gap-x-10 gap-y-1 sm:grid-cols-3">
          {footerLinks.map((l) => (
            <Link key={l.to} to={l.to} className="inline-flex h-10 items-center font-extrabold text-ink-2 hover:underline">
              {l.label}
            </Link>
          ))}
          <a
            href={PLAYTEST_FORM_URL}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex h-10 items-center font-extrabold text-ink-2 underline decoration-2 underline-offset-4 hover:no-underline"
          >
            {playtest.label}
          </a>
        </nav>
      </Container>
      <Container>
        <div className="flex flex-col gap-1 border-t-2 border-ink/15 py-5 text-[0.8125rem] text-graphite sm:flex-row sm:justify-between">
          <span>
            {brand.footerCredit}. {brand.releaseLine}.
          </span>
          <span>No account, no tracking. The game runs on your machine.</span>
        </div>
      </Container>
    </footer>
  )
}
