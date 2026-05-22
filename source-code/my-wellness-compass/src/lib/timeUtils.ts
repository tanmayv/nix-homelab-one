export function timeToMinutes(t: string): number {
  const m = t.match(/(\d+):(\d+)\s*(AM|PM)/i)
  if (!m) return Infinity
  let h = parseInt(m[1])
  const min = parseInt(m[2])
  if (m[3].toUpperCase() === 'PM' && h !== 12) h += 12
  if (m[3].toUpperCase() === 'AM' && h === 12) h = 0
  return h * 60 + min
}

export function getTaskSection(t: string): 'morning' | 'afternoon' | 'evening' | 'anytime' {
  const m = timeToMinutes(t)
  if (m === Infinity) return 'anytime'
  if (m < 720) return 'morning'
  if (m < 1080) return 'afternoon'
  return 'evening'
}

export function getTimeStatus(targetHour: number, targetMin = 0): { time: string; elapsed: boolean } {
  const now = new Date()
  const target = new Date()
  target.setHours(targetHour, targetMin, 0, 0)

  // Between midnight and 6 AM: reference yesterday's target (e.g. "3h past bedtime")
  if (now.getHours() < 6) {
    target.setDate(target.getDate() - 1)
  }

  if (now >= target) {
    const diff = now.getTime() - target.getTime()
    const h = Math.floor(diff / 3600000)
    const m = Math.floor((diff % 3600000) / 60000)
    return { time: h > 0 ? `${h}h ${m}m` : `${m}m`, elapsed: true }
  } else {
    const diff = target.getTime() - now.getTime()
    const h = Math.floor(diff / 3600000)
    const m = Math.floor((diff % 3600000) / 60000)
    return { time: h > 0 ? `${h}h ${m}m` : `${m}m`, elapsed: false }
  }
}

export function formatCountdown(targetHour: number, targetMin = 0): string {
  return getTimeStatus(targetHour, targetMin).time
}
