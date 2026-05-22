import { useState, useMemo } from 'react'
import { useLocalStorage } from '../hooks/useLocalStorage'
import { format } from 'date-fns'

export type TaskKind = 'fixed' | 'fluid'
export type TaskDay  = 'today' | 'tomorrow' | 'later'

export interface Task {
  id: string
  title: string
  kind: TaskKind
  startHour: number
  startMin: number
  duration: number
  day: TaskDay
  done: boolean
}

const DEFAULT_TASKS: Task[] = [
  { id: 'task-1', title: 'Morning standup', kind: 'fixed', startHour: 9, startMin: 0, duration: 30, day: 'today', done: false },
  { id: 'task-2', title: 'Deep work block', kind: 'fluid', startHour: 10, startMin: 0, duration: 90, day: 'today', done: false },
  { id: 'task-3', title: 'Lunch + walk outside', kind: 'fixed', startHour: 13, startMin: 0, duration: 60, day: 'today', done: false },
  { id: 'task-4', title: 'Review open PRs', kind: 'fluid', startHour: 15, startMin: 0, duration: 45, day: 'today', done: false },
  { id: 'task-5', title: '1:1 with manager', kind: 'fixed', startHour: 16, startMin: 30, duration: 30, day: 'today', done: false },
  { id: 'task-6', title: 'Plan tomorrow', kind: 'fluid', startHour: 17, startMin: 30, duration: 20, day: 'today', done: false },
  { id: 'task-7', title: 'Product demo', kind: 'fixed', startHour: 11, startMin: 0, duration: 60, day: 'tomorrow', done: false },
  { id: 'task-8', title: 'Write weekly update', kind: 'fluid', startHour: 14, startMin: 0, duration: 45, day: 'tomorrow', done: false },
  { id: 'task-9', title: 'Research new library', kind: 'fluid', startHour: 0, startMin: 0, duration: 60, day: 'later', done: false },
  { id: 'task-10', title: 'Update documentation', kind: 'fluid', startHour: 0, startMin: 0, duration: 45, day: 'later', done: false },
  { id: 'task-11', title: 'Email responses', kind: 'fluid', startHour: 0, startMin: 0, duration: 30, day: 'later', done: false },
]

const WELLNESS_PILLS = [
  { id: 'water', label: '💧 Water' },
  { id: 'snack', label: '🍎 Snack' },
  { id: 'lunch', label: '🍛 Lunch' },
  { id: 'break', label: '🌿 Break' },
  { id: 'cal',   label: '📅 Cal cleanup' },
]

const DURATION_OPTS = [15, 30, 45, 60, 90]

function fmtTime(hour: number, min: number) {
  const ampm = hour < 12 ? 'AM' : 'PM'
  const h12  = hour === 0 ? 12 : hour > 12 ? hour - 12 : hour
  return `${h12}:${min === 0 ? '00' : String(min).padStart(2, '0')} ${ampm}`
}

function fmtDuration(mins: number) {
  if (mins < 60) return `${mins} min`
  const h = Math.floor(mins / 60)
  const m = mins % 60
  return m === 0 ? `${h} hr` : `${h}h ${m}m`
}

function taskEndMin(t: Task) {
  return t.startHour * 60 + t.startMin + t.duration
}

function taskStartMin(t: Task) {
  return t.startHour * 60 + t.startMin
}

export function Day() {
  const [tasks, setTasks] = useLocalStorage<Task[]>('uw:tasks', DEFAULT_TASKS)
  const [dayView, setDayView] = useState<'today' | 'tomorrow'>('today')
  const [wellnessDone, setWellnessDone] = useLocalStorage<string[]>('uw:wellness-pills', [])
  const [addOpen, setAddOpen]     = useState(false)
  const [menuTask, setMenuTask]   = useState<Task | null>(null)
  const [editTask, setEditTask]   = useState<Task | null>(null)
  const [fitOpen, setFitOpen]     = useState(false)
  const [fitGapMin, setFitGapMin] = useState(120)
  const [toast, setToast]         = useState('')

  const [newTitle, setNewTitle]       = useState('')
  const [newKind, setNewKind]         = useState<TaskKind>('fluid')
  const [newHour, setNewHour]         = useState(9)
  const [newMin, setNewMin]           = useState(0)
  const [newDuration, setNewDuration] = useState(30)

  const nowMin = new Date().getHours() * 60 + new Date().getMinutes()
  const nowLabel = format(new Date(), 'h:mm aa')

  const dayTasks = useMemo(() =>
    tasks
      .filter(t => t.day === dayView)
      .sort((a, b) => taskStartMin(a) - taskStartMin(b)),
    [tasks, dayView]
  )

  const backlogTasks = useMemo(() =>
    tasks.filter(t => t.day === 'later' && !t.done),
    [tasks]
  )

  const doneCnt = dayTasks.filter(t => t.done).length

  function toggleDone(id: string) {
    setTasks(tasks.map(t => t.id === id ? { ...t, done: !t.done } : t))
  }

  function deleteTask(id: string) {
    setTasks(tasks.filter(t => t.id !== id))
    setMenuTask(null)
  }

  function moveTask(id: string, day: TaskDay) {
    setTasks(tasks.map(t => t.id === id ? { ...t, day } : t))
    setMenuTask(null)
  }

  function addTask() {
    if (!newTitle.trim()) return
    const task: Task = {
      id: `task-${Date.now()}`,
      title: newTitle.trim(),
      kind: newKind,
      startHour: newHour,
      startMin: newMin,
      duration: newDuration,
      day: dayView,
      done: false,
    }
    setTasks([...tasks, task])
    setNewTitle('')
    setNewKind('fluid')
    setNewHour(9)
    setNewMin(0)
    setNewDuration(30)
    setAddOpen(false)
  }

  function acceptFromBacklog(task: Task) {
    setTasks(tasks.map(t => t.id === task.id ? { ...t, day: dayView } : t))
  }

  function showToast(msg: string) {
    setToast(msg)
    setTimeout(() => setToast(''), 2400)
  }

  function smartFill(gapMin: number, gapStartHour: number, gapStartMin: number) {
    const candidates = tasks
      .filter(t => t.day === 'later' && !t.done && t.kind === 'fluid' && t.duration <= gapMin)
      .sort((a, b) => b.duration - a.duration)

    if (candidates.length > 0) {
      const best = candidates[0]
      setTasks(prev => prev.map(t =>
        t.id === best.id ? { ...t, day: dayView, startHour: gapStartHour, startMin: gapStartMin } : t
      ))
      showToast(`📌 "${best.title}" added to ${dayView}`)
    } else if (gapMin >= 45) {
      const focusTask: Task = {
        id: `focus-${Date.now()}`,
        title: '🧠 Focus block',
        kind: 'fluid',
        startHour: gapStartHour,
        startMin: gapStartMin,
        duration: Math.min(90, gapMin),
        day: dayView,
        done: false,
      }
      setTasks(prev => [...prev, focusTask])
      showToast('🧠 Focus block added')
    } else {
      showToast('Backlog empty — add tasks in Inbox')
    }
  }

  function toggleWellness(id: string) {
    setWellnessDone(prev =>
      prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]
    )
  }

  function openFit(gapMin: number) {
    setFitGapMin(gapMin)
    setFitOpen(true)
  }

  type RenderItem =
    | { type: 'task'; task: Task }
    | { type: 'now' }
    | { type: 'gap'; gapMin: number; id: string; startHour: number; startMin: number }

  const renderItems = useMemo((): RenderItem[] => {
    const items: RenderItem[] = []
    let nowInserted = false

    for (let i = 0; i < dayTasks.length; i++) {
      const t = dayTasks[i]
      const startM = taskStartMin(t)
      const endM   = taskEndMin(t)

      if (!nowInserted && nowMin <= startM) {
        items.push({ type: 'now' })
        nowInserted = true
      }

      items.push({ type: 'task', task: t })

      if (!nowInserted && nowMin <= endM) {
        items.push({ type: 'now' })
        nowInserted = true
      }

      if (i < dayTasks.length - 1) {
        const nextStart = taskStartMin(dayTasks[i + 1])
        const gap = nextStart - endM
        if (gap >= 30) {
          items.push({
            type: 'gap', gapMin: gap, id: `gap-${t.id}`,
            startHour: Math.floor(endM / 60), startMin: endM % 60,
          })
        }
      }
    }

    if (!nowInserted) items.push({ type: 'now' })
    return items
  }, [dayTasks, nowMin])

  const fitCandidates = backlogTasks.filter(t => t.duration <= fitGapMin)

  const inputStyle = {
    width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)',
    borderRadius: 10, padding: '10px 12px', color: 'var(--text)',
    fontSize: 14, fontFamily: 'inherit', outline: 'none',
  } as React.CSSProperties

  const sheetBackdrop = (
    <div style={{ position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.55)', zIndex: 45, backdropFilter: 'blur(4px)' }}
      onClick={() => { setAddOpen(false); setMenuTask(null); setEditTask(null); setFitOpen(false) }} />
  )

  return (
    <div className="screen" style={{ paddingBottom: 120 }}>
      {toast && (
        <div style={{ position: 'fixed', bottom: 88, left: '50%', transform: 'translateX(-50%)', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 20, padding: '9px 18px', fontSize: 13, fontWeight: 600, color: 'var(--text)', zIndex: 200, whiteSpace: 'nowrap', boxShadow: '0 4px 20px rgba(0,0,0,0.5)' }}>
          {toast}
        </div>
      )}
      {/* ── Header ─────────────────────────────────────── */}
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', paddingTop: 8, marginBottom: 14 }}>
        <div>
          <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', letterSpacing: '-0.3px' }}>
            {dayView === 'today' ? format(new Date(), 'EEE, MMM d') : 'Tomorrow'}
          </div>
          <div style={{ background: 'rgba(167,139,250,0.12)', border: '1px solid rgba(167,139,250,0.25)', borderRadius: 20, padding: '3px 10px', marginTop: 6, display: 'inline-flex', fontSize: 12, fontWeight: 600, color: 'var(--primary)' }}>
            {doneCnt} / {dayTasks.length} done
          </div>
        </div>
        <div style={{ display: 'flex', background: 'var(--bg2)', border: '1px solid var(--border)', borderRadius: 20, padding: 3 }}>
          {(['today', 'tomorrow'] as const).map(v => (
            <button key={v} onClick={() => setDayView(v)}
              style={{ padding: '6px 14px', borderRadius: 17, border: 'none', background: dayView === v ? 'var(--primary)' : 'none', color: dayView === v ? '#fff' : 'var(--text2)', fontSize: 12, fontWeight: 600, cursor: 'pointer', transition: 'all 0.2s', fontFamily: 'inherit' }}>
              {v === 'today' ? 'Today' : 'Tomorrow'}
            </button>
          ))}
        </div>
      </div>

      {/* ── Wellness pills ─────────────────────────────── */}
      <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', marginBottom: 14 }}>
        {WELLNESS_PILLS.map(p => {
          const done = wellnessDone.includes(p.id)
          return (
            <button key={p.id} onClick={() => toggleWellness(p.id)}
              style={{ padding: '5px 11px', borderRadius: 16, border: `1px solid ${done ? 'var(--sage)' : 'var(--border)'}`, background: done ? 'rgba(134,239,172,0.07)' : 'var(--bg2)', color: done ? 'var(--sage)' : 'var(--text2)', fontSize: 11, fontWeight: 500, cursor: 'pointer', transition: 'all 0.18s', opacity: done ? 0.6 : 1, textDecoration: done ? 'line-through' : 'none', fontFamily: 'inherit' }}>
              {p.label}
            </button>
          )
        })}
      </div>

      {/* ── Timeline ───────────────────────────────────── */}
      <div style={{ paddingBottom: 16 }}>
        {dayTasks.length === 0 ? (
          <div style={{ textAlign: 'center', padding: '48px 20px', color: 'var(--text2)', fontSize: 14 }}>
            <div style={{ fontSize: 32, marginBottom: 10 }}>📭</div>
            <div style={{ fontWeight: 600, marginBottom: 6 }}>Nothing scheduled {dayView}</div>
            <div style={{ fontSize: 12 }}>Tap + to add a task</div>
          </div>
        ) : (
          renderItems.map((item) => {
            if (item.type === 'now') {
              return (
                <div key="now-line" style={{ display: 'flex', alignItems: 'center', gap: 8, margin: '8px 0' }}>
                  <div style={{ width: 8, height: 8, borderRadius: '50%', background: '#f97316', flexShrink: 0 }} />
                  <div style={{ flex: 1, height: 1, background: 'rgba(249,115,22,0.5)' }} />
                  <div style={{ fontSize: 10, fontWeight: 700, color: '#f97316', letterSpacing: '0.04em' }}>{nowLabel}</div>
                </div>
              )
            }

            if (item.type === 'gap') {
              const isFocusHour = (item.startHour >= 9 && item.startHour < 12) || (item.startHour >= 14 && item.startHour < 18)
              const suggestFocus = isFocusHour && item.gapMin >= 45
              return (
                <div key={item.id}
                  style={{ border: '1px dashed rgba(167,139,250,0.25)', borderRadius: 10, padding: '10px 14px', marginBottom: 5 }}>
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: suggestFocus ? 8 : 0 }}>
                    <span style={{ fontSize: 12, color: 'var(--muted)', fontWeight: 500 }}>{fmtDuration(item.gapMin)} open · {fmtTime(item.startHour, item.startMin)}</span>
                    <div style={{ display: 'flex', gap: 6 }}>
                      <button onClick={() => smartFill(item.gapMin, item.startHour, item.startMin)}
                        style={{ padding: '4px 10px', borderRadius: 8, border: '1px solid rgba(134,239,172,0.35)', background: 'rgba(134,239,172,0.07)', color: 'var(--sage)', fontSize: 11, fontWeight: 700, cursor: 'pointer', fontFamily: 'inherit' }}>
                        ⚡ Smart
                      </button>
                      <button onClick={() => openFit(item.gapMin)}
                        style={{ padding: '4px 10px', borderRadius: 8, border: '1px solid rgba(167,139,250,0.25)', background: 'none', color: 'var(--primary)', fontSize: 11, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit' }}>
                        + Fill
                      </button>
                    </div>
                  </div>
                  {suggestFocus && (
                    <button
                      onClick={() => {
                        const focusTask: Task = {
                          id: `focus-${Date.now()}`,
                          title: '🧠 Focus block',
                          kind: 'fluid',
                          startHour: item.startHour,
                          startMin: item.startMin,
                          duration: Math.min(90, item.gapMin),
                          day: dayView,
                          done: false,
                        }
                        setTasks(prev => [...prev, focusTask])
                        showToast('🧠 Focus block added')
                      }}
                      style={{ width: '100%', padding: '7px 12px', borderRadius: 8, border: '1px solid rgba(253,230,138,0.25)', background: 'rgba(253,230,138,0.05)', color: 'var(--sunshine)', fontSize: 12, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit', textAlign: 'left', display: 'flex', alignItems: 'center', gap: 8 }}>
                      <span>🧠</span>
                      <span>Good window for deep focus — block it?</span>
                    </button>
                  )}
                </div>
              )
            }

            const t = item.task
            const isFixed = t.kind === 'fixed'
            return (
              <div key={t.id}
                style={{ background: 'var(--card)', border: '1px solid var(--border)', borderRadius: 12, padding: '12px 14px', marginBottom: 5, display: 'flex', alignItems: 'center', gap: 10, transition: 'opacity 0.2s', opacity: t.done ? 0.45 : 1, borderLeft: `3px solid ${isFixed ? 'var(--sky)' : 'var(--lavender)'}`, borderLeftStyle: isFixed ? 'solid' : 'dashed' }}>
                {/* Check */}
                <div onClick={() => toggleDone(t.id)}
                  style={{ width: 22, height: 22, borderRadius: '50%', border: `2px solid ${t.done ? 'var(--sage)' : 'var(--border)'}`, flexShrink: 0, cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 11, fontWeight: 700, background: t.done ? 'var(--sage)' : 'transparent', color: t.done ? '#0a1a0f' : 'transparent', transition: 'all 0.18s' }}>
                  {t.done ? '✓' : ''}
                </div>
                {/* Body */}
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: 14, fontWeight: 600, color: 'var(--text)', textDecoration: t.done ? 'line-through' : 'none' }}>{t.title}</div>
                  <div style={{ fontSize: 11, color: 'var(--text2)', marginTop: 1 }}>
                    {fmtTime(t.startHour, t.startMin)} · {fmtDuration(t.duration)}
                  </div>
                </div>
                {/* Badge */}
                <span style={{ fontSize: 10, fontWeight: 700, padding: '3px 8px', borderRadius: 8, background: isFixed ? 'rgba(125,211,252,0.1)' : 'rgba(196,181,253,0.1)', color: isFixed ? 'var(--sky)' : 'var(--lavender)', letterSpacing: '0.03em' }}>
                  {t.kind}
                </span>
                {/* Menu */}
                <button onClick={() => setMenuTask(t)}
                  style={{ background: 'none', border: 'none', color: 'var(--muted)', cursor: 'pointer', fontSize: 20, padding: '2px 4px', borderRadius: 6, lineHeight: 1 }}>⋮</button>
              </div>
            )
          })
        )}
      </div>

      {/* ── Add button ─────────────────────────────────── */}
      <button onClick={() => setAddOpen(true)}
        style={{ width: '100%', padding: 12, background: 'rgba(167,139,250,0.07)', border: '1px dashed rgba(167,139,250,0.4)', borderRadius: 12, color: 'var(--primary)', fontSize: 14, fontWeight: 600, cursor: 'pointer', textAlign: 'center', display: 'block', transition: 'all 0.2s', fontFamily: 'inherit', marginBottom: 16 }}>
        + Add task
      </button>

      {/* ── Backlog summary ────────────────────────────── */}
      {backlogTasks.length > 0 && (
        <div className="card" style={{ background: 'rgba(196,181,253,0.04)', borderColor: 'rgba(196,181,253,0.2)' }}>
          <div style={{ fontSize: 12, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.8px', color: 'var(--text2)', marginBottom: 10 }}>📋 Later · {backlogTasks.length} tasks</div>
          {backlogTasks.map(t => (
            <div key={t.id} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '8px 0', borderBottom: '1px solid rgba(45,40,80,0.5)' }}>
              <div style={{ width: 6, height: 6, borderRadius: '50%', background: 'var(--lavender)', flexShrink: 0 }} />
              <div style={{ flex: 1, fontSize: 13, fontWeight: 500, color: 'var(--text)' }}>{t.title}</div>
              <span style={{ fontSize: 10, color: 'var(--text2)', background: 'var(--bg3)', padding: '2px 7px', borderRadius: 7 }}>{fmtDuration(t.duration)}</span>
              <button onClick={() => moveTask(t.id, dayView)}
                style={{ fontSize: 11, color: 'var(--primary)', background: 'rgba(167,139,250,0.1)', border: '1px solid rgba(167,139,250,0.25)', borderRadius: 8, padding: '3px 9px', cursor: 'pointer', fontFamily: 'inherit', fontWeight: 600 }}>
                Add
              </button>
            </div>
          ))}
        </div>
      )}

      {/* ── Add task sheet ─────────────────────────────── */}
      {addOpen && (
        <>
          {sheetBackdrop}
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 17, fontWeight: 800, color: 'var(--text)', marginBottom: 14 }}>Add task</div>

            <input autoFocus value={newTitle} onChange={e => setNewTitle(e.target.value)}
              placeholder="Task title…"
              onKeyDown={e => e.key === 'Enter' && addTask()}
              style={{ ...inputStyle, marginBottom: 12 }} />

            <div style={{ display: 'flex', gap: 8, marginBottom: 14 }}>
              {(['fixed', 'fluid'] as const).map(k => (
                <button key={k} onClick={() => setNewKind(k)}
                  style={{ flex: 1, padding: '9px 4px', borderRadius: 10, border: `1px solid ${newKind === k ? (k === 'fixed' ? 'var(--sky)' : 'var(--lavender)') : 'var(--border)'}`, background: newKind === k ? (k === 'fixed' ? 'rgba(125,211,252,0.12)' : 'rgba(196,181,253,0.12)') : 'var(--bg3)', color: newKind === k ? (k === 'fixed' ? 'var(--sky)' : 'var(--lavender)') : 'var(--text2)', fontSize: 12, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit' }}>
                  {k === 'fixed' ? '🔒 Fixed time' : '💫 Flexible'}
                </button>
              ))}
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10, marginBottom: 14 }}>
              <div>
                <div style={{ fontSize: 11, color: 'var(--text2)', fontWeight: 600, marginBottom: 5 }}>Start time</div>
                <input type="time" value={`${String(newHour).padStart(2,'0')}:${String(newMin).padStart(2,'0')}`}
                  onChange={e => {
                    const [h, m] = e.target.value.split(':').map(Number)
                    setNewHour(h); setNewMin(m)
                  }}
                  style={{ ...inputStyle, colorScheme: 'dark', width: '100%' }} />
              </div>
              <div>
                <div style={{ fontSize: 11, color: 'var(--text2)', fontWeight: 600, marginBottom: 5 }}>Duration</div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                  {DURATION_OPTS.map(d => (
                    <button key={d} onClick={() => setNewDuration(d)}
                      style={{ padding: '6px 10px', borderRadius: 9, border: `1px solid ${newDuration === d ? 'var(--primary)' : 'var(--border)'}`, background: newDuration === d ? 'rgba(167,139,250,0.15)' : 'var(--bg3)', color: newDuration === d ? 'var(--primary)' : 'var(--text2)', fontSize: 11, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit' }}>
                      {d}m
                    </button>
                  ))}
                </div>
              </div>
            </div>

            <button onClick={addTask} disabled={!newTitle.trim()}
              style={{ width: '100%', padding: 13, background: newTitle.trim() ? 'var(--primary-dim)' : 'var(--bg3)', border: 'none', borderRadius: 12, color: newTitle.trim() ? '#fff' : 'var(--text2)', fontSize: 14, fontWeight: 700, cursor: newTitle.trim() ? 'pointer' : 'default', transition: 'all 0.2s', fontFamily: 'inherit' }}>
              Add to {dayView}
            </button>
          </div>
        </>
      )}

      {/* ── Task context menu ──────────────────────────── */}
      {menuTask && (
        <>
          {sheetBackdrop}
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 15, fontWeight: 700, color: 'var(--text)', marginBottom: 14, paddingRight: 32 }}>{menuTask.title}</div>
            {[
              { icon: '✏️', label: 'Edit task', action: () => { setEditTask(menuTask); setMenuTask(null) } },
              { icon: '📅', label: dayView === 'today' ? 'Move to tomorrow' : 'Move to today', action: () => moveTask(menuTask.id, dayView === 'today' ? 'tomorrow' : 'today') },
              { icon: '📋', label: 'Move to later', action: () => moveTask(menuTask.id, 'later') },
              { icon: '🗑️', label: 'Delete', action: () => deleteTask(menuTask.id), danger: true },
            ].map((opt, i) => (
              <div key={i} onClick={opt.action}
                style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '14px 0', borderBottom: '1px solid var(--border)', cursor: 'pointer', color: (opt as any).danger ? 'var(--red)' : 'var(--text)', fontSize: 14, fontWeight: 500 }}>
                <span style={{ fontSize: 19, width: 24, textAlign: 'center', flexShrink: 0 }}>{opt.icon}</span>
                {opt.label}
              </div>
            ))}
          </div>
        </>
      )}

      {/* ── Edit task sheet ────────────────────────────── */}
      {editTask && (
        <>
          {sheetBackdrop}
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 17, fontWeight: 800, color: 'var(--text)', marginBottom: 14 }}>Edit task</div>
            <input value={editTask.title} onChange={e => setEditTask({ ...editTask, title: e.target.value })}
              style={{ ...inputStyle, marginBottom: 12 }} />

            <div style={{ display: 'flex', gap: 8, marginBottom: 14 }}>
              {(['fixed', 'fluid'] as const).map(k => (
                <button key={k} onClick={() => setEditTask({ ...editTask, kind: k })}
                  style={{ flex: 1, padding: '9px 4px', borderRadius: 10, border: `1px solid ${editTask.kind === k ? (k === 'fixed' ? 'var(--sky)' : 'var(--lavender)') : 'var(--border)'}`, background: editTask.kind === k ? (k === 'fixed' ? 'rgba(125,211,252,0.12)' : 'rgba(196,181,253,0.12)') : 'var(--bg3)', color: editTask.kind === k ? (k === 'fixed' ? 'var(--sky)' : 'var(--lavender)') : 'var(--text2)', fontSize: 12, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit' }}>
                  {k === 'fixed' ? '🔒 Fixed' : '💫 Flexible'}
                </button>
              ))}
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10, marginBottom: 14 }}>
              <div>
                <div style={{ fontSize: 11, color: 'var(--text2)', fontWeight: 600, marginBottom: 5 }}>Start time</div>
                <input type="time"
                  value={`${String(editTask.startHour).padStart(2,'0')}:${String(editTask.startMin).padStart(2,'0')}`}
                  onChange={e => {
                    const [h, m] = e.target.value.split(':').map(Number)
                    setEditTask({ ...editTask, startHour: h, startMin: m })
                  }}
                  style={{ ...inputStyle, colorScheme: 'dark', width: '100%' }} />
              </div>
              <div>
                <div style={{ fontSize: 11, color: 'var(--text2)', fontWeight: 600, marginBottom: 5 }}>Duration</div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                  {DURATION_OPTS.map(d => (
                    <button key={d} onClick={() => setEditTask({ ...editTask, duration: d })}
                      style={{ padding: '6px 10px', borderRadius: 9, border: `1px solid ${editTask.duration === d ? 'var(--primary)' : 'var(--border)'}`, background: editTask.duration === d ? 'rgba(167,139,250,0.15)' : 'var(--bg3)', color: editTask.duration === d ? 'var(--primary)' : 'var(--text2)', fontSize: 11, fontWeight: 600, cursor: 'pointer', fontFamily: 'inherit' }}>
                      {d}m
                    </button>
                  ))}
                </div>
              </div>
            </div>

            <button
              onClick={() => {
                setTasks(tasks.map(t => t.id === editTask.id ? editTask : t))
                setEditTask(null)
              }}
              style={{ width: '100%', padding: 13, background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer', fontFamily: 'inherit' }}>
              Save changes
            </button>
          </div>
        </>
      )}

      {/* ── What fits? sheet ───────────────────────────── */}
      {fitOpen && (
        <>
          {sheetBackdrop}
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 17, fontWeight: 800, color: 'var(--text)', marginBottom: 4 }}>What fits?</div>
            <div style={{ fontSize: 13, color: 'var(--text2)', marginBottom: 14 }}>
              {fmtDuration(fitGapMin)} open — tasks that fit
            </div>

            {fitCandidates.length === 0 ? (
              <div style={{ textAlign: 'center', padding: '24px 0', color: 'var(--text2)', fontSize: 13 }}>
                Nothing in your backlog fits this gap.<br />
                <span style={{ color: 'var(--primary)', cursor: 'pointer' }} onClick={() => { setFitOpen(false); setAddOpen(true) }}>+ Add a task</span>
              </div>
            ) : (
              fitCandidates.map(t => (
                <div key={t.id} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: 12, border: '1px solid var(--border)', borderRadius: 11, background: 'var(--bg3)', marginBottom: 8 }}>
                  <div style={{ flex: 1 }}>
                    <div style={{ fontSize: 14, fontWeight: 600, color: 'var(--text)' }}>{t.title}</div>
                    <div style={{ fontSize: 11, color: 'var(--text2)', marginTop: 2 }}>{fmtDuration(t.duration)} · Fluid</div>
                  </div>
                  <button onClick={() => { acceptFromBacklog(t); setFitOpen(false) }}
                    style={{ padding: '7px 13px', borderRadius: 9, background: 'var(--sage)', border: 'none', color: '#0a1a0f', fontSize: 12, fontWeight: 700, cursor: 'pointer', fontFamily: 'inherit' }}>
                    Accept
                  </button>
                  <button onClick={() => {
                    const updated = tasks.map(x => x.id === t.id ? { ...x, done: true } : x)
                    setTasks(updated)
                  }}
                    style={{ padding: '7px 12px', borderRadius: 9, background: 'var(--bg2)', border: '1px solid var(--border)', color: 'var(--text2)', fontSize: 12, cursor: 'pointer', fontFamily: 'inherit', fontWeight: 500 }}>
                    Skip
                  </button>
                </div>
              ))
            )}
          </div>
        </>
      )}
    </div>
  )
}
