import { useState } from 'react'
import { useLocalStorage } from '../hooks/useLocalStorage'

export interface Profile {
  name: string
  cycleStartDate: string
  cycleLength: number
  bedtime: string
  logoffTime: string
  waterGoal: number
  officeDays: boolean[]
  height: number
  weight: number
  age: number
}

const DEFAULT_PROFILE: Profile = {
  name: 'Kamayani',
  cycleStartDate: '2026-05-15',
  cycleLength: 28,
  bedtime: '22:00',
  logoffTime: '18:00',
  waterGoal: 8,
  officeDays: [false, true, true, true, true, false, false],
  height: 162,
  weight: 56,
  age: 27,
}

const DAY_LABELS = ['S', 'M', 'T', 'W', 'T', 'F', 'S']

function SectionLabel({ label }: { label: string }) {
  return (
    <div style={{ fontSize: 11, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.9px', color: 'var(--primary)', padding: '18px 0 8px' }}>
      {label}
    </div>
  )
}

function Row({ label, sub, right }: { label: string; sub?: string; right: React.ReactNode }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '13px 0', borderBottom: '1px solid var(--border)' }}>
      <div>
        <div style={{ fontSize: 14, fontWeight: 500, color: 'var(--text)' }}>{label}</div>
        {sub && <div style={{ fontSize: 11, color: 'var(--text2)', marginTop: 2 }}>{sub}</div>}
      </div>
      {right}
    </div>
  )
}

function Stepper({ value, min, max, unit, onChange }: { value: number; min: number; max: number; unit: string; onChange: (v: number) => void }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
      <button onClick={() => onChange(Math.max(min, value - 1))}
        style={{ width: 28, height: 28, borderRadius: '50%', border: '1px solid var(--border)', background: 'var(--bg3)', color: 'var(--text)', fontSize: 16, cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>−</button>
      <span style={{ fontSize: 14, fontWeight: 700, color: 'var(--text)', minWidth: 48, textAlign: 'center' }}>{value}{unit}</span>
      <button onClick={() => onChange(Math.min(max, value + 1))}
        style={{ width: 28, height: 28, borderRadius: '50%', border: '1px solid var(--border)', background: 'var(--bg3)', color: 'var(--text)', fontSize: 16, cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>+</button>
    </div>
  )
}

export function Settings() {
  const [profile, setProfile] = useLocalStorage<Profile>('uw:profile', DEFAULT_PROFILE)
  const [saved, setSaved] = useState(false)

  function update<K extends keyof Profile>(key: K, value: Profile[K]) {
    setProfile({ ...profile, [key]: value })
    setSaved(false)
  }

  function save() {
    setSaved(true)
    setTimeout(() => setSaved(false), 2000)
  }

  function toggleOfficeDay(i: number) {
    const d = [...profile.officeDays]
    d[i] = !d[i]
    update('officeDays', d)
  }

  return (
    <div className="screen" style={{ paddingBottom: 120 }}>
      <div style={{ paddingTop: 8, marginBottom: 4 }}>
        <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', letterSpacing: '-0.3px' }}>Settings</div>
        <div style={{ fontSize: 12, color: 'var(--text2)', marginTop: 2 }}>Preferences &amp; profile</div>
      </div>

      <div className="card" style={{ marginTop: 14 }}>
        <SectionLabel label="Profile" />

        <Row label="Name"
          right={
            <input value={profile.name} onChange={e => update('name', e.target.value)}
              style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 9, padding: '7px 10px', color: 'var(--text)', fontSize: 13, fontFamily: 'inherit', outline: 'none', textAlign: 'right', width: 130 }} />
          } />

        <Row label="Age"
          right={<Stepper value={profile.age} min={16} max={80} unit=" yr" onChange={v => update('age', v)} />} />

        <Row label="Height"
          right={<Stepper value={profile.height} min={140} max={210} unit=" cm" onChange={v => update('height', v)} />} />

        <Row label="Weight"
          right={<Stepper value={profile.weight} min={35} max={150} unit=" kg" onChange={v => update('weight', v)} />} />
      </div>

      <div className="card">
        <SectionLabel label="Cycle" />

        <Row label="Last period start"
          right={
            <input type="date" value={profile.cycleStartDate} onChange={e => update('cycleStartDate', e.target.value)}
              style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 9, padding: '7px 10px', color: 'var(--text)', fontSize: 12, fontFamily: 'inherit', outline: 'none', colorScheme: 'dark', width: 148 }} />
          } />

        <Row label="Cycle length"
          right={<Stepper value={profile.cycleLength} min={21} max={40} unit=" d" onChange={v => update('cycleLength', v)} />} />
      </div>

      <div className="card">
        <SectionLabel label="Schedule" />

        <Row label="Log-off time" sub="Work ends at"
          right={
            <input type="time" value={profile.logoffTime} onChange={e => update('logoffTime', e.target.value)}
              style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 9, padding: '7px 10px', color: 'var(--text)', fontSize: 13, fontFamily: 'inherit', outline: 'none', colorScheme: 'dark', width: 100 }} />
          } />

        <Row label="Bedtime"
          right={
            <input type="time" value={profile.bedtime} onChange={e => update('bedtime', e.target.value)}
              style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 9, padding: '7px 10px', color: 'var(--text)', fontSize: 13, fontFamily: 'inherit', outline: 'none', colorScheme: 'dark', width: 100 }} />
          } />

        <div style={{ padding: '13px 0', borderBottom: '1px solid var(--border)' }}>
          <div style={{ fontSize: 14, fontWeight: 500, color: 'var(--text)', marginBottom: 10 }}>Office days</div>
          <div style={{ display: 'flex', gap: 6 }}>
            {DAY_LABELS.map((d, i) => (
              <button key={i} onClick={() => toggleOfficeDay(i)}
                style={{ width: 36, height: 36, borderRadius: '50%', border: `1px solid ${profile.officeDays[i] ? 'var(--primary)' : 'var(--border)'}`, background: profile.officeDays[i] ? 'rgba(167,139,250,0.18)' : 'var(--bg3)', color: profile.officeDays[i] ? 'var(--primary)' : 'var(--text2)', fontSize: 11, fontWeight: 700, cursor: 'pointer', transition: 'all 0.18s' }}>
                {d}
              </button>
            ))}
          </div>
        </div>
      </div>

      <div className="card">
        <SectionLabel label="Goals" />

        <Row label="Daily water goal"
          right={<Stepper value={profile.waterGoal} min={4} max={16} unit=" gl" onChange={v => update('waterGoal', v)} />} />
      </div>

      <div className="card" style={{ background: 'rgba(134,239,172,0.05)', borderColor: 'rgba(134,239,172,0.2)' }}>
        <SectionLabel label="Data" />

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '9px 0', borderBottom: '1px solid var(--border)' }}>
          <div style={{ fontSize: 14, fontWeight: 500, color: 'var(--text)' }}>Ultrahuman ring</div>
          <div style={{ fontSize: 11, fontWeight: 700, color: 'var(--sage)', background: 'rgba(134,239,172,0.12)', border: '1px solid rgba(134,239,172,0.3)', borderRadius: 8, padding: '3px 9px' }}>Connected</div>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '9px 0' }}>
          <div style={{ fontSize: 14, fontWeight: 500, color: 'var(--text)' }}>Supabase sync</div>
          <div style={{ fontSize: 11, fontWeight: 700, color: 'var(--sky)', background: 'rgba(125,211,252,0.12)', border: '1px solid rgba(125,211,252,0.3)', borderRadius: 8, padding: '3px 9px' }}>Active</div>
        </div>
      </div>

      <button onClick={save}
        style={{ width: '100%', padding: 14, background: saved ? 'rgba(134,239,172,0.2)' : 'var(--primary-dim)', border: saved ? '1px solid rgba(134,239,172,0.5)' : 'none', borderRadius: 14, color: saved ? 'var(--sage)' : '#fff', fontSize: 15, fontWeight: 700, cursor: 'pointer', transition: 'all 0.25s', marginTop: 4 }}>
        {saved ? '✓ Saved' : 'Save settings'}
      </button>
    </div>
  )
}
