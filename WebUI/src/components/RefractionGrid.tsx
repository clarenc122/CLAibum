const GRID_COLS = 26
const GRID_ROWS = 5

const gridFade = (col: number, row: number) => {
  const distance = Math.hypot((col - (GRID_COLS - 1) / 2) / (GRID_COLS / 2), (row - (GRID_ROWS - 1) / 2) / (GRID_ROWS / 2))
  return Math.min(1, Math.max(0, (1 - distance) / 0.55)) * 0.65
}

export function RefractionGrid({ className = '' }: { className?: string }) {
  return (
    <div
      aria-hidden
      className={`pointer-events-none grid grid-cols-[repeat(26,44px)] ${className}`}
    >
      {Array.from({ length: GRID_COLS * GRID_ROWS }, (_, i) => (
        <span
          key={i}
          className="relative h-9 w-[44px]"
          style={{ opacity: gridFade(i % GRID_COLS, Math.floor(i / GRID_COLS)) }}
        >
          <span className="absolute inset-x-0 top-0 h-px bg-black/10 dark:bg-white/12" />
          <span className="absolute inset-y-0 left-0 w-px bg-black/10 dark:bg-white/12" />
        </span>
      ))}
    </div>
  )
}
