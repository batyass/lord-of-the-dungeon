import { Expand, ExternalLink, Play, RotateCcw } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'

import { GAME_URL, play } from '../content'
import { Button, ButtonAnchor, IconButton } from './Button'
import { Tag } from './UI'

type Status = 'idle' | 'loading' | 'ready' | 'error'

/**
 * The real Godot Web export, mounted on demand from the host that stores the
 * large build (see GAME_URL). The build is ~180 MB, so the frame only exists
 * after the visitor asks for it, and it posts `ltd:ready` once the engine runs.
 */
export function GameEmbed() {
  const [status, setStatus] = useState<Status>('idle')
  const [error, setError] = useState('')
  const [run, setRun] = useState(0)
  const stageRef = useRef<HTMLDivElement>(null)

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
      }
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  const start = () => {
    setStatus('loading')
    setError('')
  }

  const restart = () => {
    setStatus('loading')
    setError('')
    setRun((n) => n + 1)
  }

  const fullscreen = () => {
    const stage = stageRef.current
    if (!stage) return
    if (document.fullscreenElement) void document.exitFullscreen()
    else void stage.requestFullscreen?.()
  }

  const running = status === 'ready' || status === 'loading' || status === 'error'

  return (
    <div className="flex flex-col gap-3">
      <div
        ref={stageRef}
        className="relative aspect-video w-full flex-auto overflow-hidden rounded-[var(--radius-lg)] border-[3.5px] border-ink bg-ink shadow-[var(--shadow-offset)]"
      >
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
            {status !== 'ready' && (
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
          <div className="paper-grain relative grid h-full place-items-center px-6 text-center">
            <div className="flex flex-col items-center">
              <Tag tone="butter" className="mb-4">
                Godot web build
              </Tag>
              <p className="font-display text-[2rem] leading-none font-black sm:text-[2.75rem]">Lord of the Dungeon</p>
              <p className="mt-3 max-w-md text-[0.9375rem] text-graphite">{play.loadBody}</p>
              <Button size="lg" className="mt-6" onClick={start} icon={<Play className="size-4" strokeWidth={3} />}>
                {play.load}
              </Button>
              <p className="mt-4 text-[0.8125rem] text-graphite">{play.controlsNote}</p>
            </div>
          </div>
        )}
      </div>

      <div className="flex flex-wrap items-center gap-2">
        <Button variant="paper" size="sm" disabled={!running} onClick={restart} icon={<RotateCcw className="size-4" strokeWidth={2.75} />}>
          {play.reload}
        </Button>
        <Button variant="paper" size="sm" disabled={status !== 'ready'} onClick={fullscreen} icon={<Expand className="size-4" strokeWidth={2.75} />}>
          {play.fullscreen}
        </Button>
        <ButtonAnchor href={GAME_URL} target="_blank" rel="noreferrer" size="sm" variant="ghost" icon={<ExternalLink className="size-4" strokeWidth={2.75} />}>
          {play.open}
        </ButtonAnchor>
        <span className="ml-auto inline-flex items-center gap-2">
          <IconButton aria-label="Game status" tone="ghost" disabled className="size-8">
            <span className={status === 'ready' ? 'block size-2.5 rounded-full bg-ok' : status === 'error' ? 'block size-2.5 rounded-full bg-alert' : 'block size-2.5 rounded-full bg-pencil'} />
          </IconButton>
          <span className="text-[0.8125rem] font-extrabold text-graphite">{status === 'ready' ? play.loaded : status === 'error' ? 'Stopped' : play.sizeNote}</span>
        </span>
      </div>
    </div>
  )
}
