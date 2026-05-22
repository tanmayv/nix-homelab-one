import { useState } from 'react'
import { format, addDays, startOfWeek } from 'date-fns'
import { timeToMinutes, getTaskSection } from '../lib/timeUtils'

type Task = { id: number; text: string; time: string; done: boolean; badge?: string }

// 30-min slots 6 AM – 11 PM
const QUICK_TIMES: string[] = []
for (let h = 6; h <= 23; h++) {
  for (const m of [0, 30]) {
    if (h === 23 && m === 30) continue
    const ampm = h < 12 ? 'AM' : 'PM'
    const h12  = h === 0 ? 12 : h > 12 ? h - 12 : h
    QUICK_TIMES.push(`${h12}:${m === 0 ? '00' : '30'} ${ampm}`)
  }
}

function timeInputToDisplay(val: string): string {
  if (!val) return ''
  const [hStr, mStr] = val.split(':')
  const h = parseInt(hStr)
  const m = parseInt(mStr)
  const ampm = h < 12 ? 'AM' : 'PM'
  const h12  = h === 0 ? 12 : h > 12 ? h - 12 : h
  return `${h12}:${m === 0 ? '00' : String(m).padStart(2, '0')} ${ampm}`
}

const INITIAL_TASKS: Task[] = [
  { id: 1, text: 'Take iron supplement', time: '8:00 AM', done: true },
  { id: 2, text: 'Morning check-in', time: '8:30 AM', done: true },
  { id: 3, text: 'Deep work block', time: '10:00 AM', done: false, badge: 'work' },
  { id: 4, text: 'Strength session', time: '2:00 PM', done: false },
  { id: 5, text: 'Meal prep for tomorrow', time: '4:00 PM', done: false },
  { id: 6, text: 'Wind down — no screens', time: '10:00 PM', done: false },
  { id: 7, text: 'Reply to Priya re: weekend plan', time: '', done: false },
]

const SECTION_CONFIG = [
  { key: 'morning' as const,   icon: '🌅', color: 'var(--sky)',      label: 'Morning' },
  { key: 'afternoon' as const, icon: '☀️', color: 'var(--sunshine)', label: 'Afternoon' },
  { key: 'evening' as const,   icon: '🌙', color: 'var(--lavender)', label: 'Evening' },
  { key: 'anytime' as const,   icon: '···', color: 'var(--text2)',    label: 'Anytime' },
]

function groupAndSort(tasks: Task[]) {
  const groups: Record<string, Task[]> = { morning: [], afternoon: [], evening: [], anytime: [] }
  tasks.forEach(t => {
    const section = t.time ? getTaskSection(t.time) : 'anytime'
    groups[section].push(t)
  })
  for (const key of ['morning', 'afternoon', 'evening']) {
    groups[key].sort((a, b) => timeToMinutes(a.time) - timeToMinutes(b.time))
  }
  return groups
}

export function Todo() {
  const today = new Date()
  const weekStart = startOfWeek(today, { weekStartsOn: 1 })
  const days = Array.from({ length: 7 }, (_, i) => addDays(weekStart, i))
  const [selectedDate, setSelectedDate] = useState(today)

  const [tasks, setTasks] = useState<Task[]>(INITIAL_TASKS)
  const [focusDismissed, setFocusDismissed] = useState(false)
  const [addOpen, setAddOpen] = useState(false)
  const [timeOpen, setTimeOpen] = useState(false)
  const [editingTask, setEditingTask] = useState<number | null>(null)
  const [newName, setNewName]           = useState('')
  const [newTime, setNewTime]           = useState('')
  const [customTime, setCustomTime]     = useState('')
  const [newCustomTime, setNewCustomTime] = useState('')
  let nextId = tasks.reduce((m, t) => Math.max(m, t.id), 0) + 1

  const groups = groupAndSort(tasks)

  function toggleTask(id: number) {
    setTasks(tasks.map(t => t.id === id ? { ...t, done: !t.done } : t))
  }

  function openTimePicker(id: number) {
    setEditingTask(id)
    setTimeOpen(true)
  }

  function setTaskTime(time: string) {
    if (editingTask !== null) {
      setTasks(tasks.map(t => t.id === editingTask ? { ...t, time: time === 'Anytime' ? '' : time } : t))
    }
    setTimeOpen(false)
    setEditingTask(null)
  }

  function addTask() {
    if (!newName.trim()) { setAddOpen(false); return }
    const task: Task = { id: nextId++, text: newName.trim(), time: newTime === 'Anytime' ? '' : newTime, done: false }
    setTasks([...tasks, task])
    setNewName('')
    setNewTime('')
    setAddOpen(false)
  }

  return (
    <div className="screen">
      {/* Header */}
      <div style={{ marginBottom: 14, paddingTop: 8 }}>
        <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', marginBottom: 10, letterSpacing: '-0.3px' }}>Today's Plan</div>
        {/* Date strip */}
        <div style={{ display: 'flex', gap: 6, overflowX: 'auto', paddingBottom: 4, scrollbarWidth: 'none' }}>
          {days.map((d, i) => {
            const isToday = format(d, 'yyyy-MM-dd') === format(today, 'yyyy-MM-dd')
            const isSel = format(d, 'yyyy-MM-dd') === format(selectedDate, 'yyyy-MM-dd')
            return (
              <div key={i} onClick={() => setSelectedDate(d)} style={{ flexShrink: 0, width: 44, padding: '8px 4px', borderRadius: 12, border: `1px solid ${isSel ? 'var(--primary)' : 'var(--border)'}`, background: isSel ? 'var(--primary-dim)' : 'var(--bg3)', textAlign: 'center', cursor: 'pointer' }}>
                <div style={{ fontSize: 10, color: isSel ? 'rgba(255,255,255,0.7)' : 'var(--text2)', fontWeight: 600, textTransform: 'uppercase' }}>{format(d, 'EEE').slice(0, 1)}</div>
                <div style={{ fontSize: 16, fontWeight: 700, color: isToday ? 'var(--primary)' : 'var(--text)', marginTop: 2 }}>{format(d, 'd')}</div>
              </div>
            )
          })}
        </div>
      </div>

      {/* Focus strip */}
      {!focusDismissed && (
        <div className="focus-strip">
          <span>💡</span>
          <span style={{ flex: 1, fontSize: 12, color: 'var(--text)' }}>Recovery strong — deep work + strength today</span>
          <button onClick={() => setFocusDismissed(true)} style={{ background: 'none', border: 'none', color: 'var(--text2)', cursor: 'pointer', fontSize: 16 }}>×</button>
        </div>
      )}

      {/* Task card */}
      <div className="card" style={{ padding: '4px 16px 10px' }}>
        {SECTION_CONFIG.map(({ key, icon, color, label }) => {
          const items = groups[key]
          if (!items.length) return null
          return (
            <div key={key}>
              <div className="block-head">
                <span style={{ color }}>{icon}</span> {label}
              </div>
              {items.map(task => (
                <div key={task.id} className="tc" onClick={() => toggleTask(task.id)}>
                  <div className={`tc-check${task.done ? ' done' : ''}`}>{task.done ? '✓' : ''}</div>
                  <div className={`tc-text${task.done ? ' done' : ''}`}>{task.text}</div>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 5, flexShrink: 0 }}>
                    {task.badge && <span className="tc-badge-sm">{task.badge}</span>}
                    <span
                      className={`tc-time${!task.time ? ' tc-addtime' : ''}`}
                      onClick={e => { e.stopPropagation(); openTimePicker(task.id) }}
                    >
                      {task.time || '+ time'}
                    </span>
                  </div>
                </div>
              ))}
            </div>
          )
        })}
      </div>

      <button className="add-btn" onClick={() => setAddOpen(true)}>+ Add task</button>

      {/* Time picker sheet */}
      {timeOpen && (
        <>
          <div className="sheet-backdrop" onClick={() => setTimeOpen(false)} />
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 16, fontWeight: 700, color: 'var(--text)', marginBottom: 12 }}>When?</div>
            {/* Quick slots — scrollable */}
            <div style={{ overflowY: 'auto', maxHeight: 220, marginBottom: 14, scrollbarWidth: 'none' }}>
              <div className="time-grid">
                {QUICK_TIMES.map(t => (
                  <div key={t} className="time-opt" onClick={() => { setCustomTime(''); setTaskTime(t) }}>{t}</div>
                ))}
                <div className="time-opt" style={{ gridColumn: 'span 2' }} onClick={() => { setCustomTime(''); setTaskTime('Anytime') }}>Anytime</div>
              </div>
            </div>
            {/* Custom time input */}
            <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text2)', marginBottom: 8 }}>Or pick a specific time</div>
            <div style={{ display: 'flex', gap: 8, marginBottom: 14 }}>
              <input
                type="time"
                value={customTime}
                onChange={e => setCustomTime(e.target.value)}
                style={{ flex: 1, background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '10px 12px', color: 'var(--text)', fontSize: 14, fontFamily: 'inherit', outline: 'none', colorScheme: 'dark' }}
              />
              <button
                onClick={() => { if (customTime) { setTaskTime(timeInputToDisplay(customTime)); setCustomTime('') } }}
                disabled={!customTime}
                style={{ padding: '10px 16px', background: customTime ? 'var(--primary-dim)' : 'var(--bg3)', border: 'none', borderRadius: 10, color: customTime ? '#fff' : 'var(--text2)', fontSize: 13, fontWeight: 600, cursor: customTime ? 'pointer' : 'default' }}>
                Set
              </button>
            </div>
            <div onClick={() => setTaskTime('')} style={{ textAlign: 'center', fontSize: 13, color: 'var(--red)', cursor: 'pointer', padding: '4px 0' }}>Remove time</div>
          </div>
        </>
      )}

      {/* Add task sheet */}
      {addOpen && (
        <>
          <div className="sheet-backdrop" onClick={() => setAddOpen(false)} />
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 16, fontWeight: 700, color: 'var(--text)', marginBottom: 12 }}>New task</div>
            <input
              autoFocus
              value={newName}
              onChange={e => setNewName(e.target.value)}
              onKeyDown={e => e.key === 'Enter' && addTask()}
              placeholder="What needs doing?"
              style={{ width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '10px 12px', color: 'var(--text)', fontSize: 13, fontFamily: 'inherit', outline: 'none', marginBottom: 12 }}
            />
            <div style={{ fontSize: 12, color: 'var(--text2)', fontWeight: 600, marginBottom: 8 }}>When?</div>
            {/* Quick slots — scrollable */}
            <div style={{ overflowY: 'auto', maxHeight: 180, marginBottom: 12, scrollbarWidth: 'none' }}>
              <div className="time-grid">
                {QUICK_TIMES.map(t => (
                  <div key={t} className={`time-opt${newTime === t ? ' selected' : ''}`} onClick={() => { setNewCustomTime(''); setNewTime(t) }}>{t}</div>
                ))}
                <div className={`time-opt${newTime === 'Anytime' ? ' selected' : ''}`} style={{ gridColumn: 'span 2' }} onClick={() => { setNewCustomTime(''); setNewTime('Anytime') }}>Anytime</div>
              </div>
            </div>
            {/* Custom time input */}
            <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text2)', marginBottom: 8 }}>Or pick a specific time</div>
            <div style={{ display: 'flex', gap: 8, marginBottom: 14 }}>
              <input
                type="time"
                value={newCustomTime}
                onChange={e => { setNewCustomTime(e.target.value); setNewTime(timeInputToDisplay(e.target.value)) }}
                style={{ flex: 1, background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '10px 12px', color: 'var(--text)', fontSize: 14, fontFamily: 'inherit', outline: 'none', colorScheme: 'dark' }}
              />
            </div>
            {newTime && (
              <div style={{ fontSize: 12, color: 'var(--primary)', marginBottom: 8 }}>⏰ {newTime === 'Anytime' ? 'No specific time' : newTime}</div>
            )}
            <button onClick={addTask} style={{ width: '100%', padding: 13, background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer' }}>Add task</button>
          </div>
        </>
      )}
    </div>
  )
}
