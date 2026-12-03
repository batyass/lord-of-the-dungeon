import { ButtonLink } from '../components/Button'
import { Container, Frame } from '../components/UI'
import { notFound } from '../content'
import { useDocumentTitle } from '../lib/useDocumentTitle'

export function NotFound() {
  useDocumentTitle('Not found')
  return (
    <Container>
      <Frame className="flex min-h-[520px] flex-col items-center justify-center px-6 py-16 text-center">
        <p className="font-display text-[6rem] leading-none font-black">404</p>
        <h1 className="mt-2 font-display text-[2.5rem] leading-none font-black">{notFound.title}</h1>
        <p className="mt-3 max-w-md text-graphite">{notFound.body}</p>
        <div className="mt-8 flex flex-wrap justify-center gap-4">
          <ButtonLink to="/">{notFound.home}</ButtonLink>
          <ButtonLink to="/play" variant="paper">
            {notFound.play}
          </ButtonLink>
        </div>
      </Frame>
    </Container>
  )
}
