import { useState, useEffect } from 'react'
import { useUltrahuman } from '../hooks/useUltrahuman'
import { useCycleDay } from '../hooks/useCycleDay'
import { getPhase, PHASE_LABEL, getPhaseColor } from '../lib/cyclePhase'
import { useLocalStorage } from '../hooks/useLocalStorage'
import { format, addDays } from 'date-fns'

type Rating = 1 | 2 | 3 | 4 | 5

const RATING_LABELS: Record<Rating, { label: string; color: string }> = {
  1: { label: 'Very low', color: 'var(--red)' },
  2: { label: 'Low',      color: 'var(--peach)' },
  3: { label: 'Okay',     color: 'var(--sunshine)' },
  4: { label: 'Good',     color: 'var(--sage)' },
  5: { label: 'Great',    color: 'var(--sky)' },
}

const BODY_SCAN = [
  { secs: 15, text: "Close your eyes. Take a slow breath in... and out. Let your shoulders drop away from your ears." },
  { secs: 15, text: "Notice your jaw. If it's clenched, let it soften. Unclench your hands. Release your forehead." },
  { secs: 15, text: "Scan down through your neck and chest. Feel each breath moving through you. No need to change it." },
  { secs: 15, text: "Move to your belly. Let it be soft. You don't have to hold anything in right now." },
  { secs: 15, text: "Notice your hips and lower back. If there's tension, just acknowledge it. You don't have to fix it." },
  { secs: 15, text: "Down to your legs and feet. Feel the weight of your body. Feel the ground beneath you." },
  { secs: 15, text: "Take one full breath from your feet to your crown. Slow inhale... long exhale. You're here." },
  { secs: 5,  text: "Open your eyes when you're ready." },
]

function RatingRow({ label, emoji, value, onChange }: { label: string; emoji: string; value: Rating | 0; onChange: (v: Rating) => void }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 10 }}>
      <span style={{ fontSize: 15, width: 20, flexShrink: 0 }}>{emoji}</span>
      <span style={{ fontSize: 12, fontWeight: 600, color: 'var(--text2)', width: 36, flexShrink: 0 }}>{label}</span>
      <div style={{ display: 'flex', gap: 6, flex: 1 }}>
        {([1, 2, 3, 4, 5] as Rating[]).map(n => (
          <button key={n} onClick={() => onChange(n)} style={{ width: 34, height: 34, borderRadius: '50%', border: `2px solid ${value === n ? RATING_LABELS[n].color : 'var(--border)'}`, background: value === n ? `${RATING_LABELS[n].color}22` : 'var(--bg3)', color: value === n ? RATING_LABELS[n].color : 'var(--text2)', fontSize: 13, fontWeight: 700, cursor: 'pointer', transition: 'all 0.15s', flexShrink: 0 }}>{n}</button>
        ))}
      </div>
      {value > 0 && <span style={{ fontSize: 11, color: RATING_LABELS[value as Rating].color, fontWeight: 600, flexShrink: 0 }}>{RATING_LABELS[value as Rating].label}</span>}
    </div>
  )
}

function Collapsible({ title, children }: { title: string; children: React.ReactNode }) {
  const [open, setOpen] = useState(false)
  return (
    <div style={{ borderTop: '1px solid var(--border)', paddingTop: 2 }}>
      <div onClick={() => setOpen(!open)} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '10px 0', cursor: 'pointer' }}>
        <span style={{ fontSize: 14, color: 'var(--text)', fontWeight: 600 }}>{title}</span>
        <span style={{ color: 'var(--text2)', transition: 'transform 0.2s', transform: open ? 'rotate(180deg)' : 'none', fontSize: 12 }}>▼</span>
      </div>
      {open && <div style={{ paddingBottom: 8 }}>{children}</div>}
    </div>
  )
}

export function Rhythm() {
  const ring = useUltrahuman()
  const cycleDay = useCycleDay()
  const phase = getPhase(cycleDay)
  const todayKey = format(new Date(), 'yyyy-MM-dd')

  const [bodyRating, setBodyRating] = useLocalStorage<Rating | 0>(`uw:body:${todayKey}`, 0)
  const [mindRating, setMindRating] = useLocalStorage<Rating | 0>(`uw:mind:${todayKey}`, 0)
  const [moodRating, setMoodRating] = useLocalStorage<Rating | 0>(`uw:mood:${todayKey}`, 0)
  const [note, setNote]             = useLocalStorage(`uw:note:${todayKey}`, '')
  const [weekNote, setWeekNote]     = useLocalStorage(`uw:weeknote:${format(new Date(), 'yyyy-ww')}`, '')
  const [monthNote, setMonthNote]   = useLocalStorage(`uw:monthnote:${format(new Date(), 'yyyy-MM')}`, '')

  const anyRated = bodyRating > 0 || mindRating > 0 || moodRating > 0
  const lowRated = bodyRating > 0 && bodyRating <= 2 || mindRating > 0 && mindRating <= 2

  const [scanActive, setScanActive]   = useState(false)
  const [scanSecs, setScanSecs]       = useState(0)

  useEffect(() => {
    if (!scanActive) { setScanSecs(0); return }
    const t = setInterval(() => setScanSecs(s => s + 1), 1000)
    return () => clearInterval(t)
  }, [scanActive])

  const currentScan = (() => {
    let rem = scanSecs
    for (let i = 0; i < BODY_SCAN.length; i++) {
      if (rem < BODY_SCAN[i].secs) return { ...BODY_SCAN[i], idx: i, pct: Math.round(scanSecs / BODY_SCAN.reduce((s, p) => s + p.secs, 0) * 100) }
      rem -= BODY_SCAN[i].secs
    }
    return null
  })()

  // 7-day mock trend — last 6 days + today from ring
  const TREND = [
    { r: 72, s: 74 }, { r: 65, s: 68 }, { r: 84, s: 80 },
    { r: 58, s: 62 }, { r: 79, s: 77 }, { r: 81, s: 75 },
    { r: ring.recovery.score, s: ring.sleep.score },
  ].map((d, i) => ({
    label: format(addDays(new Date(), i - 6), 'EEE').slice(0, 1),
    recovery: d.r,
    sleep: d.s,
    isToday: i === 6,
  }))

  return (
    <div className="screen">
      <div style={{ paddingTop: 8, marginBottom: 16 }}>
        <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', letterSpacing: '-0.3px' }}>Rhythm</div>
        <div style={{ fontSize: 12, color: 'var(--text2)', marginTop: 2 }}>
          <span style={{ color: getPhaseColor(phase) }}>{PHASE_LABEL[phase]}</span> phase · Day {cycleDay}
        </div>
      </div>

      {/* Bio signals from ring */}
      <div style={{ display: 'flex', gap: 8, marginBottom: 12 }}>
        {[
          { icon: '💜', label: 'Recovery', value: ring.recovery.score, unit: '', color: 'var(--lavender)' },
          { icon: '😴', label: 'Sleep', value: ring.sleep.score, unit: '', color: 'var(--sky)' },
          { icon: '⚡', label: 'HRV', value: ring.recovery.hrv, unit: 'ms', color: 'var(--sage)' },
        ].map(s => (
          <div key={s.label} className="bsig">
            <div style={{ fontSize: 20 }}>{s.icon}</div>
            <div style={{ fontSize: 10, color: 'var(--text2)', textTransform: 'uppercase', letterSpacing: '0.5px', margin: '4px 0 2px' }}>{s.label}</div>
            <div style={{ fontSize: 22, color: s.color, fontWeight: 900, letterSpacing: '-0.5px' }}>{s.value}<span style={{ fontSize: 12, color: 'var(--text2)', fontWeight: 400 }}>{s.unit}</span></div>
          </div>
        ))}
      </div>

      {/* 7-day recovery + sleep trend */}
      <div className="card">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12 }}>
          <div className="card-title" style={{ marginBottom: 0 }}>📈 7-day trend</div>
          <div style={{ display: 'flex', gap: 12, fontSize: 10, color: 'var(--text2)' }}>
            <span style={{ display: 'flex', alignItems: 'center', gap: 4 }}><span style={{ width: 8, height: 8, borderRadius: 2, background: 'var(--lavender)', display: 'inline-block' }} />Recovery</span>
            <span style={{ display: 'flex', alignItems: 'center', gap: 4 }}><span style={{ width: 8, height: 8, borderRadius: 2, background: 'var(--sky)', display: 'inline-block' }} />Sleep</span>
          </div>
        </div>
        <div style={{ display: 'flex', gap: 6, alignItems: 'flex-end', height: 72 }}>
          {TREND.map((d, i) => (
            <div key={i} style={{ flex: 1, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 2 }}>
              <div style={{ width: '100%', display: 'flex', gap: 2, alignItems: 'flex-end', height: 56 }}>
                <div style={{ flex: 1, borderRadius: '3px 3px 0 0', background: d.isToday ? 'var(--lavender)' : 'rgba(196,181,253,0.45)', height: `${d.recovery}%`, transition: 'height 0.4s' }} />
                <div style={{ flex: 1, borderRadius: '3px 3px 0 0', background: d.isToday ? 'var(--sky)' : 'rgba(125,211,252,0.35)', height: `${d.sleep}%`, transition: 'height 0.4s' }} />
              </div>
              <div style={{ fontSize: 9, fontWeight: 700, textTransform: 'uppercase', color: d.isToday ? 'var(--primary)' : 'var(--text2)' }}>{d.label}</div>
            </div>
          ))}
        </div>
        <div style={{ display: 'flex', justifyContent: 'space-between', marginTop: 10, fontSize: 11, color: 'var(--text2)' }}>
          <span>7-day avg recovery: <span style={{ color: 'var(--lavender)', fontWeight: 700 }}>{Math.round(TREND.reduce((s, d) => s + d.recovery, 0) / 7)}</span></span>
          <span>Sleep: <span style={{ color: 'var(--sky)', fontWeight: 700 }}>{Math.round(TREND.reduce((s, d) => s + d.sleep, 0) / 7)}</span></span>
        </div>
      </div>

      {/* How are you feeling — 3-dimension check-in */}
      <div className="card">
        <div className="card-title">🪞 How are you feeling?</div>
        <RatingRow label="Body" emoji="💪" value={bodyRating}  onChange={setBodyRating} />
        <RatingRow label="Mind" emoji="🧠" value={mindRating}  onChange={setMindRating} />
        <RatingRow label="Mood" emoji="😊" value={moodRating}  onChange={setMoodRating} />
        {anyRated && (
          <div style={{ marginTop: 4, borderTop: '1px solid var(--border)', paddingTop: 10 }}>
            <div style={{ fontSize: 11, color: 'var(--text2)', marginBottom: 6 }}>What's shaping how you feel today?</div>
            <textarea className="reflect-area" value={note} onChange={e => setNote(e.target.value)} rows={2} placeholder="Sleep, food, cycle, stress, exercise..." />
          </div>
        )}
        {lowRated && (
          <div style={{ marginTop: 10, borderTop: '1px solid var(--border)', paddingTop: 10, display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
            <div>
              <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text)' }}>2-min body scan?</div>
              <div style={{ fontSize: 11, color: 'var(--text2)', marginTop: 2 }}>A quiet reset for low-energy days.</div>
            </div>
            <button onClick={() => setScanActive(true)}
              style={{ padding: '8px 14px', background: 'rgba(196,181,253,0.12)', border: '1px solid rgba(196,181,253,0.3)', borderRadius: 10, color: 'var(--lavender)', fontSize: 12, fontWeight: 600, cursor: 'pointer', flexShrink: 0 }}>
              Start
            </button>
          </div>
        )}
      </div>

      {/* Phase context */}
      <div style={{ background: `${getPhaseColor(phase)}0d`, border: `1px solid ${getPhaseColor(phase)}30`, borderRadius: 14, padding: '12px 14px', marginBottom: 10 }}>
        <div style={{ fontSize: 11, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.6px', color: getPhaseColor(phase), marginBottom: 6 }}>🌙 {PHASE_LABEL[phase]} Phase · Day {cycleDay}</div>
        <div style={{ fontSize: 13, color: 'var(--text)', lineHeight: 1.5 }}>
          {phase === 'follicular' ? "Rising energy, creative peak. Good for starting new projects, social plans, and higher intensity exercise. Your brain is primed for learning." :
           phase === 'ovulation' ? "Peak energy and confidence. Best time for important conversations, public speaking, and intense workouts. Window is short — use it." :
           phase === 'earlyLuteal' ? "Steady and focused. Great for detail-oriented work and consistent training. Energy starts to shift mid-phase — watch your signals." :
           phase === 'lateLuteal' ? "Conservation mode. Body is preparing for menstruation. Prioritise rest, nourishing foods, and gentle movement." :
           "Rest and reset. Lower energy is expected and protective. Light movement, warmth, and iron-rich foods support recovery."}
        </div>
      </div>

      {/* ── Body scan overlay ──────────────────────────── */}
      {scanActive && (
        <div className="freeze-overlay" style={{ justifyContent: 'center', gap: 0 }}>
          {currentScan ? (
            <>
              {/* Progress bar */}
              <div style={{ position: 'absolute', top: 0, left: 0, right: 0, height: 3, background: 'var(--border)', borderRadius: 0 }}>
                <div style={{ height: '100%', background: 'var(--lavender)', width: `${currentScan.pct}%`, transition: 'width 1s linear', borderRadius: 0 }} />
              </div>
              <div style={{ fontSize: 11, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '1px', color: 'var(--text2)', marginBottom: 48 }}>
                Body scan · {currentScan.idx + 1} of {BODY_SCAN.length}
              </div>
              <div style={{ maxWidth: 300, minHeight: 100, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <div
                  key={currentScan.idx}
                  className={currentScan.secs === 5 ? 'scan-prompt-short' : 'scan-prompt'}
                  style={{ fontSize: 18, fontWeight: 500, color: 'var(--text)', lineHeight: 1.7, textAlign: 'center' }}
                >
                  {currentScan.text}
                </div>
              </div>
              <button onClick={() => setScanActive(false)}
                style={{ marginTop: 60, padding: '10px 28px', background: 'none', border: '1px solid var(--border)', borderRadius: 12, color: 'var(--text2)', fontSize: 13, cursor: 'pointer' }}>
                Stop
              </button>
            </>
          ) : (
            <>
              <div style={{ fontSize: 42, marginBottom: 16 }}>🌿</div>
              <div style={{ fontSize: 22, fontWeight: 800, color: 'var(--text)', marginBottom: 10 }}>Done.</div>
              <div style={{ fontSize: 14, color: 'var(--text2)', lineHeight: 1.6, marginBottom: 28, maxWidth: 260, textAlign: 'center' }}>
                Two minutes for yourself. Notice if anything shifted.
              </div>
              <button onClick={() => setScanActive(false)}
                style={{ padding: '13px 36px', background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer' }}>
                Done
              </button>
            </>
          )}
        </div>
      )}

      {/* Reflections */}
      <div className="card">
        <Collapsible title="Weekly note">
          <textarea className="reflect-area" value={weekNote} onChange={e => setWeekNote(e.target.value)} rows={3} placeholder="What went well this week? Any blockers?" />
        </Collapsible>
        <Collapsible title="Monthly patterns">
          <textarea className="reflect-area" value={monthNote} onChange={e => setMonthNote(e.target.value)} rows={3} placeholder="Patterns I'm noticing this month..." />
        </Collapsible>
        <Collapsible title="Quarterly themes">
          <textarea className="reflect-area" rows={3} placeholder="Bigger themes — energy, health, work, relationships..." />
        </Collapsible>
      </div>
    </div>
  )
}
