import { Expand, ExternalLink, Minimize, Play, RotateCcw } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'

import { GAME_URL, INTRO_VIDEO, play } from '../content'
import { cx } from '../lib/cx'
import { Button, ButtonAnchor, IconButton } from './Button'
import { Tag } from './UI'

type Status = 'idle' | 'loading' | 'ready' | 'error'
/** idle: the poster. intro: the film is playing. game: the frame is on show. */
type Phase = 'idle' | 'intro' | 'game'

/**
 * The real Godot Web export, mounted on demand from the host that stores the
 * large build (see GAME_URL). The build is ~180 MB, so the frame only exists
 * after the visitor asks for it, and it posts `ltd:ready` once the engine runs.
 *
 * The intro film is mounted from the start and started from the click (so the
 * browser lets it play with sound). It runs over the frame while the build
 * downloads behind it, which hides the first load instead of showing a spinner.
 */
export function GameEmbed() {
  const [status, setStatus] = useState<Status>('idle')
  const [phase, setPhase] = useState<Phase>('idle')
  const [error, setError] = useState('')
  const [run, setRun] = useState(0)
  /** The frame covers the page itself: the fallback where fullscreen is refused. */
  const [cinema, setCinema] = useState(false)
  const stageRef = useRef<HTMLDivElement>(null)
  const videoRef = useRef<HTMLVideoElement>(null)

  useEffect(() => {
    const origin = new URL(GAME_URL, window.location.href).origin
    const onMessage = (event: MessageEvent) => {
      if (event.origin !== origin) return
      const data = event.data as { type?: unknown; message?: unknown } | null
      if (!data || typeof data.type !== 'string') return
      if (data.type === 'ltd:ready') {
        setStatus('ready')
        setError('')
      } else if (data.type === 'ltd:error') {
        setStatus('error')
        setError(String(data.message ?? '').slice(0, 180) || 'The game build could not start.')
      } else if (data.type === 'ltd:quit') {
        // Quit from the game's menu: a browser cannot close its tab, so the
        // build asks us to take it down. Dropping the frame stops its audio
        // and canvas and puts the page back on the load card.
        videoRef.current?.pause()
        setPhase('idle')
        setStatus('idle')
        setError('')
        setRun((n) => n + 1)
        setCinema(false)
        if (document.fullscreenElement) void document.exitFullscreen().catch(() => {})
      }
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  // While a battle is running, warn before the page is left or reloaded. This
  // catches a stray back button, refresh or closed tab before the run is lost.
  useEffect(() => {
    if (phase === 'idle' || status === 'error') return
    const onBeforeUnload = (event: BeforeUnloadEvent) => {
      event.preventDefault()
      event.returnValue = ''
    }
    window.addEventListener('beforeunload', onBeforeUnload)
    return () => window.removeEventListener('beforeunload', onBeforeUnload)
  }, [phase, status])

  // Cover mode covers the page, so the page must not scroll behind it, and
  // Escape or the close button brings it back.
  useEffect(() => {
    if (!cinema) return
    const previous = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setCinema(false)
    }
    window.addEventListener('keydown', onKey)
    return () => {
      document.body.style.overflow = previous
      window.removeEventListener('keydown', onKey)
    }
  }, [cinema])

  const start = () => {
    setStatus('loading')
    setError('')
    // The click is a user gesture, so the frame may take the whole screen at
    // once: the intro film plays fullscreen instead of asking for it later.
    fullscreen()
    const video = videoRef.current
    if (!video) {
      setPhase('game')
      return
    }
    // Called straight from the click, so sound is allowed; the iframe below
    // loads while the film runs.
    setPhase('intro')
    video.currentTime = 0
    void video.play().catch(() => setPhase('game'))
  }

  const endIntro = () => {
    videoRef.current?.pause()
    setPhase('game')
  }

  const restart = () => {
    if (phase === 'game' && status === 'ready' && !window.confirm('Restart the game? The current battle will be lost.')) {
      return
    }
    videoRef.current?.pause()
    setStatus('loading')
    setError('')
    setPhase('game')
    setRun((n) => n + 1)
  }

  const fullscreen = () => {
    const stage = stageRef.current
    if (!stage) return
    if (document.fullscreenElement) {
      void document.exitFullscreen()
      return
    }
    if (cinema) {
      setCinema(false)
      return
    }
    // iPhone and iPad refuse fullscreen on anything but a video. When the
    // request is missing, fails or does nothing, the frame covers the page
    // instead, so the button works on every phone.
    const request = stage.requestFullscreen?.()
    if (!request) {
      setCinema(true)
      return
    }
    void request.catch(() => setCinema(true))
    window.setTimeout(() => {
      if (!document.fullscreenElement) setCinema(true)
    }, 600)
  }

  const running = phase !== 'idle'

  return (
    <div className="flex flex-col gap-3">
      <div
        ref={stageRef}
        className={cx(
          'overflow-hidden bg-ink',
          cinema
            ? 'fixed inset-0 z-50 h-[100dvh] w-screen'
            : 'relative aspect-video w-full flex-auto rounded-[var(--radius-lg)] border-[3.5px] border-ink shadow-[var(--shadow-offset)]',
        )}
      >
        {cinema && (
          <button
            type="button"
            onClick={() => setCinema(false)}
            aria-label="Leave the full screen"
            className="absolute top-3 right-3 z-40 inline-flex size-12 items-center justify-center rounded-full border-2 border-white/35 bg-ink/85 text-white"
          >
            <Minimize className="size-5" strokeWidth={2.75} />
          </button>
        )}
        <video
          ref={videoRef}
          src={INTRO_VIDEO}
          preload="auto"
          playsInline
          aria-hidden={phase !== 'intro'}
          onEnded={() => phase === 'intro' && endIntro()}
          /* A failed film must never start the build on its own, so only an
             error during the intro falls through to the frame. */
          onError={() => phase === 'intro' && endIntro()}
          className={cx(
            'absolute inset-0 z-30 h-full w-full bg-ink object-cover transition-opacity duration-500',
            phase === 'intro' ? 'opacity-100' : 'pointer-events-none opacity-0',
          )}
        />

        {running ? (
          <>
            <iframe
              key={run}
              src={GAME_URL}
              title="Lord of the Dungeon — playable web build"
              className="h-full w-full border-0 bg-black"
              allow="autoplay; fullscreen; gamepad"
              allowFullScreen
            />
            {phase === 'game' && status !== 'ready' && (
              <div className="absolute inset-0 grid place-items-center bg-ink p-4 text-center text-white">
                {status === 'error' ? (
                  <div className="flex max-w-md flex-col items-center gap-3">
                    <p className="font-display text-[1.5rem] leading-none font-black">The build did not start</p>
                    <p className="text-[0.875rem] text-white/70">{error}</p>
                    <Button variant="paper" size="sm" onClick={restart} icon={<RotateCcw className="size-4" strokeWidth={2.75} />}>
                      {play.reload}
                    </Button>
                  </div>
                ) : (
                  <div className="flex flex-col items-center gap-3">
                    <span aria-hidden="true" className="size-10 animate-spin rounded-full border-[3px] border-white/25 border-t-white" />
                    <p className="font-display text-[1.5rem] leading-none font-black">{play.loading}</p>
                    <p className="max-w-sm text-[0.875rem] text-white/65">{play.sizeNote}</p>
                  </div>
                )}
              </div>
            )}
          </>
        ) : (
          <div className="paper-grain relative grid h-full place-items-center px-4 text-center sm:px-6">
            {/* A phone shows the frame 16:9 and only ~200 px tall, so the tag and
                the body text step aside: the load button must stay on screen. */}
            <div className="flex flex-col items-center">
              <div className="mb-4 hidden sm:block">
                <Tag tone="butter">Godot web build</Tag>
              </div>
              <p className="font-display text-[1.25rem] leading-none font-black sm:text-[2rem] md:text-[2.75rem]">Lord of the Dungeon</p>
              <p className="mt-3 hidden max-w-md text-[0.9375rem] text-graphite sm:block">{play.loadBody}</p>
              <Button size="lg" className="mt-4 sm:mt-6" onClick={start} icon={<Play className="size-4" strokeWidth={3} />}>
                {play.load}
              </Button>
            </div>
          </div>
        )}

        {phase === 'intro' && (
          <div className="absolute inset-0 z-40 flex flex-col justify-end bg-gradient-to-t from-ink/95 via-ink/15 to-transparent p-4">
            <div className="flex items-end justify-between gap-3">
              <p className="font-display text-[1.25rem] leading-none font-black text-white">{play.introTitle}</p>
              <button
                type="button"
                onClick={endIntro}
                className="shrink-0 text-[0.75rem] font-extrabold text-white/55 underline decoration-white/25 underline-offset-4 transition-colors hover:text-white hover:decoration-white/60 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white"
              >
                {play.skipIntro}
              </button>
            </div>
          </div>
        )}
      </div>

      <div className="flex flex-wrap items-center gap-2">
        <Button variant="paper" size="sm" disabled={!running} onClick={restart} icon={<RotateCcw className="size-4" strokeWidth={2.75} />}>
          {play.reload}
        </Button>
        <Button variant="paper" size="sm" disabled={!running} onClick={fullscreen} icon={<Expand className="size-4" strokeWidth={2.75} />}>
          {play.fullscreen}
        </Button>
        <ButtonAnchor href={GAME_URL} target="_blank" rel="noreferrer" size="sm" variant="ghost" icon={<ExternalLink className="size-4" strokeWidth={2.75} />}>
          {play.open}
        </ButtonAnchor>
        <span className="ml-auto inline-flex items-center gap-2">
          <IconButton aria-label="Game status" tone="ghost" disabled className="size-8">
            <span className={status === 'ready' ? 'block size-2.5 rounded-full bg-ok' : status === 'error' ? 'block size-2.5 rounded-full bg-alert' : 'block size-2.5 rounded-full bg-pencil'} />
          </IconButton>
          <span className="text-[0.8125rem] font-extrabold text-graphite">
            {phase === 'intro' ? play.introNote : status === 'ready' ? play.loaded : status === 'error' ? 'Stopped' : play.sizeNote}
          </span>
        </span>
      </div>
    </div>
  )
}
