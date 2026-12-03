import { useEffect, useRef } from 'react'

import { cx } from '../lib/cx'

/*
  The stacked logotype. The O in LORD is an eye: its pupil looks up and drifts
  toward the pointer. With reduced motion it holds still.
*/
function Eye() {
  return (
    <span className="relative inline-block">
      O
      <span aria-hidden="true" className="absolute top-[29.5%] left-1/2 block h-[38%] w-[0.26em] -translate-x-1/2 overflow-hidden rounded-[50%]" style={{ background: 'var(--eye-white, var(--color-paper))' }}>
        <span className="absolute top-[12%] left-1/2 block size-[0.17em] transition-transform duration-150 ease-out" style={{ transform: 'translate(calc(-50% + var(--look-x, 0) * 0.04em), calc(var(--look-y, -0.6) * 0.03em))' }}>
          <span className="round block h-full w-full animate-blink rounded-full" style={{ background: 'var(--eye-ink, var(--color-ink))' }} />
        </span>
      </span>
    </span>
  )
}

export function Wordmark({ className, as: As = 'h1', follow = true }: { className?: string; as?: 'h1' | 'div'; follow?: boolean }) {
  const ref = useRef<HTMLElement>(null)
  useEffect(() => {
    const el = ref.current
    if (!el || !follow || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    let frame = 0
    const onMove = (e: PointerEvent) => {
      cancelAnimationFrame(frame)
      frame = requestAnimationFrame(() => {
        const r = el.getBoundingClientRect()
        const dx = (e.clientX - (r.left + r.width / 2)) / (window.innerWidth / 2)
        const dy = (e.clientY - (r.top + r.height * 0.2)) / (window.innerHeight / 2)
        el.style.setProperty('--look-x', String(Math.max(-1, Math.min(1, dx))))
        el.style.setProperty('--look-y', String(Math.max(-1, Math.min(0.6, dy))))
      })
    }
    window.addEventListener('pointermove', onMove)
    return () => {
      cancelAnimationFrame(frame)
      window.removeEventListener('pointermove', onMove)
    }
  }, [follow])
  return (
    <As ref={ref as never} role={As === 'div' ? 'img' : undefined} aria-label="Lord of the Dungeon" className={cx('font-display leading-[0.86] font-black tracking-[0.02em] text-ink uppercase select-none', className)}>
      <span aria-hidden="true" className="block">
        L<Eye />RD
      </span>
      <span aria-hidden="true" className="block">
        of the
      </span>
      <span aria-hidden="true" className="block">
        Dungeon
      </span>
    </As>
  )
}

/** Small horizontal mark for the header: a crown and the name. */
export function Logo({ className }: { className?: string }) {
  return (
    <span className={cx('inline-flex items-center gap-2', className)}>
      <svg viewBox="0 0 32 24" className="h-6 w-auto text-ink" aria-hidden="true">
        <path d="M4 20h24l-2-13-6 5-4-8-4 8-6-5Z" fill="#fff" stroke="currentColor" strokeWidth="2.6" strokeLinejoin="round" />
        <path d="M5 22.5h22" stroke="currentColor" strokeWidth="3" strokeLinecap="round" />
        <circle cx="16" cy="8" r="1.8" fill="currentColor" />
      </svg>
      <span className="font-display text-[0.75rem] leading-none font-black tracking-[0.06em] whitespace-nowrap uppercase min-[360px]:text-[0.9rem] sm:text-[1.0625rem]">Lord of the Dungeon</span>
    </span>
  )
}
