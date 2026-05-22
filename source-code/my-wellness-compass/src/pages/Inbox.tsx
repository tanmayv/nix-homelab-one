import { useState, useMemo } from 'react'
import { useLocalStorage } from '../hooks/useLocalStorage'
import type { Task, TaskDay, TaskKind } from './Day'

interface ParsedCard {
  id: string
  title: string
  kind: TaskKind
  duration: number
  hint: string
  startHour: number
  startMin: number
}

const LATER_MONTHS = ['May', 'Jun', 'Jul']
const LATER_MONTH_IDX = 1 // June
const DAYS_IN_MONTH = [0, 31, 30, 31]
const FIRST_DOW = 1 // June 1 2026 = Monday

function fmtDuration(mins: number) {
  if (mins < 60) return `${mins} min`
  const h = Math.floor(mins / 60)
  const m = mins % 60
  return m === 0 ? `${h} hr` : `${h}h ${m}m`
}

function parseTasksFromText(text: string): ParsedCard[] {
  const lines = text
    .split(/[\n,]+/)
    .map(s => s.trim())
    .filter(s => s.length > 4)

  return lines.map((line, i) => {
    const lower = line.toLowerCase()

    const kind: TaskKind = /meet|call|standup|demo|presentation|interview|sync|standup|check-in/.test(lower)
      ? 'fixed' : 'fluid'

    let duration = 30
    if (/\b2\s*h(r|our)/.test(lower)) duration = 120
    else if (/\b1\.5\s*h/.test(lower)) duration = 90
    else if (/\b1\s*h(r|our)/.test(lower)) duration = 60
    else if (/45\s*min/.test(lower)) duration = 45
    else if (/\b2\s*h/.test(lower)) duration = 120
    else if (/write|draft|document|report|review|research|design/.test(lower)) duration = 45
    else if (/meet|call|sync|standup/.test(lower)) duration = 60

    let startHour = 9
    let startMin  = 0
    const timeMatch = lower.match(/at\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?/)
    if (timeMatch) {
      let h = parseInt(timeMatch[1])
      const m = timeMatch[2] ? parseInt(timeMatch[2]) : 0
      if (timeMatch[3] === 'pm' && h < 12) h += 12
      if (timeMatch[3] === 'am' && h === 12) h = 0
      startHour = h
      startMin  = m
    }

    let hint = ''
    if (/by friday|end of week|eow/.test(lower)) hint = '⚠ Due end of week'
    else if (/by tomorrow|tomorrow/.test(lower)) hint = '📅 Due tomorrow'
    else if (/by eod|today|asap|urgent/.test(lower)) hint = '🔥 Due today'
    else if (/next week/.test(lower)) hint = '📋 Next week'
    else if (/cst|est|pst|gmt|ist/.test(lower)) hint = '🌍 Timezone: convert before scheduling'
    else if (kind === 'fixed') hint = `🔒 Fixed — add to calendar`
    else hint = '💫 Flexible — slot when ready'

    const title = line.replace(/\bat\s*\d{1,2}(:\d{2})?\s*(am|pm)?/i, '').replace(/^\s*[-•]\s*/, '').trim()

    return {
      id: `parsed-${Date.now()}-${i}`,
      title: title.charAt(0).toUpperCase() + title.slice(1),
      kind,
      duration,
      hint,
      startHour,
      startMin,
    }
  })
}

export function Inbox() {
  const [tasks, setTasks] = useLocalStorage<Task[]>('uw:tasks', [])
  const [jotText, setJotText]     = useState('')
  const [parsing, setParsing]     = useState(false)
  const [parsed, setParsed]       = useState<ParsedCard[]>([])
  const [dismissed, setDismissed] = useState<Set<string>>(new Set())
  const [routed, setRouted]       = useState<Map<string, string>>(new Map())
  const [calOpen, setCalOpen]     = useState(false)
  const [selDay, setSelDay]       = useState<number | null>(null)

  const laterTasks = useMemo(
    () => tasks.filter(t => t.day === 'later'),
    [tasks]
  )

  const calDots = useMemo(() => {
    const dots = new Set<number>()
    laterTasks.forEach(t => {
      if (t.startHour > 0) dots.add(t.startHour) // re-using startHour as day-of-month when day='later'
    })
    return dots
  }, [laterTasks])

  function analyze() {
    if (!jotText.trim()) return
    setParsing(true)
    setParsed([])
    setTimeout(() => {
      const cards = parseTasksFromText(jotText)
      setParsed(cards)
      setParsing(false)
    }, 1100)
  }

  function routeCard(card: ParsedCard, to: TaskDay) {
    const task: Task = {
      id: `inbox-${Date.now()}-${card.id}`,
      title: card.title,
      kind: card.kind,
      startHour: to === 'later' ? 0 : card.startHour,
      startMin: to === 'later' ? 0 : card.startMin,
      duration: card.duration,
      day: to,
      done: false,
    }
    setTasks(prev => [...prev, task])
    setRouted(prev => new Map(prev).set(card.id, to))
  }

  function dismissCard(id: string) {
    setDismissed(prev => new Set(prev).add(id))
  }

  const visibleParsed = parsed.filter(c => !dismissed.has(c.id))

  const filteredLaterTasks = selDay !== null ? laterTasks : laterTasks

  return (
    <div className="screen" style={{ paddingBottom: 120 }}>
      <div style={{ paddingTop: 8, marginBottom: 14 }}>
        <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', letterSpacing: '-0.3px' }}>Inbox</div>
        <div style={{ fontSize: 12, color: 'var(--text2)', marginTop: 2 }}>Capture · triage · schedule</div>
      </div>

      {/* ── Jot area ───────────────────────────────────── */}
      <div className="card">
        <div style={{ fontSize: 12, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.8px', color: 'var(--text2)', marginBottom: 10 }}>
          📝 Jot it down
        </div>
        <textarea
          value={jotText}
          onChange={e => setJotText(e.target.value)}
          rows={4}
          placeholder={'Type anything — tasks, commitments, ideas...\ne.g. "Meet Priya in CST this week for 1hr"\n"Submit expense report by Friday"\n"Draft Q2 review doc"'}
          style={{ width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 12, padding: 14, color: 'var(--text)', fontFamily: 'inherit', fontSize: 14, fontWeight: 400, resize: 'none', lineHeight: 1.6, outline: 'none', transition: 'border-color 0.2s' }}
          onFocus={e => (e.target.style.borderColor = 'rgba(167,139,250,0.5)')}
          onBlur={e => (e.target.style.borderColor = 'var(--border)')}
        />
        <button onClick={analyze} disabled={parsing || !jotText.trim()}
          style={{ width: '100%', padding: 13, borderRadius: 12, border: 'none', background: (parsing || !jotText.trim()) ? 'var(--bg3)' : 'var(--primary)', color: (parsing || !jotText.trim()) ? 'var(--text2)' : '#fff', fontFamily: 'inherit', fontSize: 14, fontWeight: 700, cursor: (parsing || !jotText.trim()) ? 'default' : 'pointer', marginTop: 8, letterSpacing: '0.01em', transition: 'all 0.2s' }}>
          {parsing ? 'Analyzing…' : 'Analyze with Claude →'}
        </button>
      </div>

      {/* ── Parsed cards ───────────────────────────────── */}
      {visibleParsed.length > 0 && (
        <>
          <div style={{ fontSize: 11, fontWeight: 700, letterSpacing: '0.08em', textTransform: 'uppercase', color: 'var(--muted)', padding: '8px 0 10px' }}>
            Parsed tasks
          </div>
          {visibleParsed.map(card => {
            const isRouted = routed.has(card.id)
            const dest = routed.get(card.id)
            return (
              <div key={card.id}
                style={{ background: 'var(--card)', border: `1px solid ${isRouted ? 'rgba(134,239,172,0.3)' : 'var(--border)'}`, borderRadius: 12, padding: 13, marginBottom: 8, opacity: isRouted ? 0.6 : 1, transition: 'all 0.25s' }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
                  <div style={{ flex: 1, fontSize: 14, fontWeight: 600, color: 'var(--text)' }}>{card.title}</div>
                  <span style={{ fontSize: 10, fontWeight: 700, padding: '3px 8px', borderRadius: 8, background: card.kind === 'fixed' ? 'rgba(125,211,252,0.1)' : 'rgba(196,181,253,0.1)', color: card.kind === 'fixed' ? 'var(--sky)' : 'var(--lavender)' }}>
                    {card.kind}
                  </span>
                  <span style={{ fontSize: 11, color: 'var(--text2)', fontWeight: 500 }}>{fmtDuration(card.duration)}</span>
                </div>
                <div style={{ fontSize: 11, color: 'var(--text2)', background: 'var(--bg3)', padding: '5px 9px', borderRadius: 8, marginBottom: 9, fontWeight: 500 }}>
                  {card.hint}
                </div>
                {isRouted ? (
                  <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--sage)' }}>
                    ✓ Added to {dest}
                  </div>
                ) : (
                  <div style={{ display: 'flex', gap: 6 }}>
                    {(['today', 'tomorrow', 'later'] as TaskDay[]).map(dest => (
                      <button key={dest} onClick={() => routeCard(card, dest)}
                        style={{ flex: 1, padding: '8px 4px', borderRadius: 9, border: '1px solid var(--border)', background: 'var(--bg2)', color: 'var(--text2)', fontSize: 11, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit', textAlign: 'center', letterSpacing: '0.02em', transition: 'all 0.15s', textTransform: 'capitalize' }}
                        onMouseEnter={e => { e.currentTarget.style.borderColor = 'var(--primary)'; e.currentTarget.style.color = 'var(--primary)' }}
                        onMouseLeave={e => { e.currentTarget.style.borderColor = 'var(--border)'; e.currentTarget.style.color = 'var(--text2)' }}>
                        {dest === 'today' ? 'Today' : dest === 'tomorrow' ? 'Tomorrow' : 'Later'}
                      </button>
                    ))}
                    <button onClick={() => dismissCard(card.id)}
                      style={{ width: 34, height: 34, borderRadius: 9, border: '1px solid var(--border)', background: 'var(--bg2)', color: 'var(--muted)', fontSize: 14, cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                      ✕
                    </button>
                  </div>
                )}
              </div>
            )
          })}

          {visibleParsed.length > 0 && !visibleParsed.some(c => !routed.has(c.id)) && (
            <button onClick={() => { setParsed([]); setJotText(''); setRouted(new Map()); setDismissed(new Set()) }}
              style={{ width: '100%', padding: 11, background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 12, color: 'var(--text2)', fontSize: 13, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit', marginBottom: 12 }}>
              Clear · add more
            </button>
          )}
        </>
      )}

      {/* ── Later section ──────────────────────────────── */}
      <div style={{ marginTop: 12 }}>
        <div onClick={() => setCalOpen(!calOpen)}
          style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '10px 14px', background: 'var(--bg2)', border: '1px solid var(--border)', borderRadius: 12, cursor: 'pointer', marginBottom: 6 }}>
          <div style={{ fontSize: 13, fontWeight: 700, color: 'var(--text2)', letterSpacing: '0.01em' }}>
            📋 Later · {laterTasks.length} tasks
          </div>
          <span style={{ fontSize: 11, color: 'var(--text2)', transform: calOpen ? 'rotate(180deg)' : 'none', transition: 'transform 0.2s', display: 'inline-block' }}>▼</span>
        </div>

        {calOpen && (
          <div className="card" style={{ marginBottom: 8 }}>
            {/* Mini calendar */}
            <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--text)', marginBottom: 8, display: 'flex', gap: 8 }}>
              {LATER_MONTHS.map((m, i) => (
                <button key={m} style={{ padding: '4px 10px', borderRadius: 10, border: `1px solid ${i === LATER_MONTH_IDX ? 'var(--primary)' : 'var(--border)'}`, background: i === LATER_MONTH_IDX ? 'rgba(167,139,250,0.15)' : 'var(--bg3)', color: i === LATER_MONTH_IDX ? 'var(--primary)' : 'var(--text2)', fontSize: 12, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit' }}>{m}</button>
              ))}
            </div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 2, marginBottom: 4 }}>
              {['S','M','T','W','T','F','S'].map((d, i) => (
                <div key={i} style={{ fontSize: 9, fontWeight: 700, color: 'var(--muted)', textAlign: 'center', padding: '4px 0', letterSpacing: '0.06em', textTransform: 'uppercase' }}>{d}</div>
              ))}
            </div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 2 }}>
              {/* Empty cells for first week offset */}
              {Array.from({ length: FIRST_DOW }).map((_, i) => <div key={`e${i}`} />)}
              {Array.from({ length: DAYS_IN_MONTH[LATER_MONTH_IDX + 1] }).map((_, i) => {
                const day = i + 1
                const hasDot = calDots.has(day)
                const isToday = day === 22
                const isSel  = selDay === day
                return (
                  <div key={day} onClick={() => setSelDay(isSel ? null : day)}
                    style={{ height: 30, borderRadius: 7, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 12, fontWeight: 500, cursor: 'pointer', position: 'relative', background: isSel ? 'rgba(167,139,250,0.2)' : 'transparent', color: isToday ? 'var(--primary)' : 'var(--text2)' }}>
                    {day}
                    {hasDot && <div style={{ position: 'absolute', bottom: 3, left: '50%', transform: 'translateX(-50%)', width: 4, height: 4, borderRadius: '50%', background: 'var(--primary)' }} />}
                  </div>
                )
              })}
            </div>
          </div>
        )}

        {/* Upcoming tasks */}
        {laterTasks.length === 0 ? (
          <div style={{ textAlign: 'center', padding: '24px 0', color: 'var(--text2)', fontSize: 13 }}>
            No tasks scheduled for later yet.<br />
            <span style={{ fontSize: 12 }}>Route parsed tasks here using the "Later" button above.</span>
          </div>
        ) : (
          <div className="card" style={{ padding: 0 }}>
            {filteredLaterTasks.map((t, i) => (
              <div key={t.id} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '10px 16px', borderBottom: i < laterTasks.length - 1 ? '1px solid var(--border)' : 'none' }}>
                <div style={{ width: 6, height: 6, borderRadius: '50%', background: 'var(--lavender)', flexShrink: 0 }} />
                <div style={{ flex: 1, fontSize: 13, fontWeight: 500, color: 'var(--text)' }}>{t.title}</div>
                <span style={{ fontSize: 10, fontWeight: 600, color: 'var(--text2)' }}>{fmtDuration(t.duration)}</span>
                <button
                  onClick={() => setTasks(prev => prev.filter(x => x.id !== t.id))}
                  style={{ background: 'none', border: 'none', color: 'var(--muted)', cursor: 'pointer', fontSize: 14, padding: '2px 4px', lineHeight: 1, transition: 'color 0.15s' }}
                  onMouseEnter={e => (e.currentTarget.style.color = 'var(--red)')}
                  onMouseLeave={e => (e.currentTarget.style.color = 'var(--muted)')}>
                  ✕
                </button>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  )
}
