import { useState } from 'react'
import { useUltrahuman } from '../hooks/useUltrahuman'

const HRV_TREND = [52, 54, 56, 55, 58, 57, 58]
const HRV_DAYS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']

const PHASE_SLEEP = [
  { phase: 'Menstrual', score: 72, color: 'var(--red)' },
  { phase: 'Follicular', score: 85, color: 'var(--lavender)' },
  { phase: 'Ovulation', score: 88, color: 'var(--sunshine)' },
  { phase: 'Luteal', score: 74, color: 'var(--peach)' },
]

const REPORT_MARKERS = [
  { name: 'Hemoglobin', value: '11.2 g/dL', badge: 'rbadge-low', label: '↓ Low' },
  { name: 'Ferritin', value: '14 μg/L', badge: 'rbadge-low', label: '↓ Low' },
  { name: 'Vitamin D', value: '28 ng/mL', badge: 'rbadge-warn', label: '~ Borderline' },
  { name: 'B12', value: '520 pg/mL', badge: 'rbadge-ok', label: '✓ OK' },
  { name: 'TSH', value: '2.1 mIU/L', badge: 'rbadge-ok', label: '✓ OK' },
]

const EXPERIMENTS_COMPLETED = [
  { name: '🌙 Earlier bedtime (10:15 PM)', result: '✓ Sleep improved +6pts average', detail: 'Ran 7 days · Sleep 85 vs 79 baseline' },
  { name: '🏃 Walk before lunch on office days', result: '✓ Afternoon recovery +9pts', detail: 'Ran 10 days · Recovery 83 vs 74' },
]

export function Insights() {
  const ring = useUltrahuman()
  const [range, setRange] = useState('14d')
  const [reportOpen, setReportOpen] = useState(false)
  const [expOpen, setExpOpen] = useState(false)
  const [healthOpen, setHealthOpen] = useState(false)

  const maxHrv = Math.max(...HRV_TREND)

  return (
    <div className="screen">
      <div style={{ paddingTop: 8, marginBottom: 16 }}>
        <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', letterSpacing: '-0.3px' }}>Insights</div>
        <div style={{ fontSize: 12, color: 'var(--text2)', marginTop: 2 }}>Health patterns · {new Date().toLocaleDateString('en-IN', { month: 'long', year: 'numeric' })}</div>
      </div>

      {/* Time range */}
      <div style={{ display: 'flex', gap: 6, marginBottom: 14 }}>
        {['7d', '14d', '30d', '90d'].map(r => (
          <button key={r} className={`trbtn${range === r ? ' active' : ''}`} onClick={() => setRange(r)}>{r}</button>
        ))}
      </div>

      {/* Health Reports — collapsible */}
      <button
        onClick={() => setHealthOpen(v => !v)}
        style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', width: '100%', background: 'var(--card)', border: '1px solid var(--border)', borderRadius: 14, padding: '12px 16px', marginBottom: 10, cursor: 'pointer', fontFamily: 'inherit' }}
      >
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <span style={{ fontSize: 16 }}>🩺</span>
          <span style={{ fontSize: 14, fontWeight: 700, color: 'var(--text)' }}>Health Reports</span>
          <span className="rbadge rbadge-low" style={{ fontSize: 10 }}>2 flags</span>
        </div>
        <span style={{ fontSize: 18, color: 'var(--text2)', transform: healthOpen ? 'rotate(180deg)' : 'none', transition: 'transform 0.2s', display: 'inline-block' }}>›</span>
      </button>

      {healthOpen && (
        <>
          <div className="card" style={{ marginBottom: 10 }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 10 }}>
              <div style={{ fontSize: 11, color: 'var(--text2)' }}>Feb 15, 2026</div>
              <button onClick={() => setReportOpen(true)} style={{ background: 'rgba(167,139,250,0.1)', border: '1px solid var(--primary-dim)', borderRadius: 8, padding: '5px 12px', color: 'var(--primary)', fontSize: 12, fontWeight: 600, cursor: 'pointer' }}>+ Upload</button>
            </div>
            {REPORT_MARKERS.map(m => (
              <div key={m.name} className="report-row">
                <div style={{ fontSize: 13, color: 'var(--text)' }}>{m.name}</div>
                <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                  <span style={{ fontSize: 12, color: 'var(--text2)' }}>{m.value}</span>
                  <span className={`rbadge ${m.badge}`}>{m.label}</span>
                </div>
              </div>
            ))}
          </div>

          <div className="section-label">From Your Reports</div>
          <div className="card">
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12 }}>
              <div style={{ fontSize: 14, fontWeight: 700, color: 'var(--text)' }}>📊 Monthly Health Insights</div>
              <div style={{ fontSize: 11, color: 'var(--text2)' }}>Feb report + May tracking</div>
            </div>
            <div className="mi-row">
              <div className="mi-head">
                <span style={{ fontSize: 16 }}>🩸</span>
                <span style={{ fontSize: 13, fontWeight: 700, color: 'var(--text)' }}>Iron — still low</span>
                <span className="rbadge rbadge-low">↓ Ferritin 14 μg/L</span>
              </div>
              <div className="mi-detail">Iron-rich meals logged this month: <b style={{ color: 'var(--text)' }}>8 / 28 days (29%)</b>. Consistent food intake matters more than supplements alone.</div>
              <div className="mi-suggest">
                <b style={{ color: 'var(--primary)' }}>Try these this week:</b><br />
                · Spinach dal + squeeze of lemon (Vit C triples iron absorption)<br />
                · Rajma chawal — kidney beans are high-iron, easy to batch cook<br />
                · Pair any iron meal with amla, guava, or orange wedge
              </div>
            </div>
            <div className="mi-row">
              <div className="mi-head">
                <span style={{ fontSize: 16 }}>☀️</span>
                <span style={{ fontSize: 13, fontWeight: 700, color: 'var(--text)' }}>Vitamin D — improving</span>
                <span className="rbadge rbadge-warn">~ 28 ng/mL</span>
              </div>
              <div className="mi-detail">Supplement logged <b style={{ color: 'var(--text)' }}>76% of days</b>. Aim for 90%+ to see the level move. Take with a fatty meal for better absorption.</div>
            </div>
            <div className="mi-row" style={{ borderBottom: 'none' }}>
              <div className="mi-head">
                <span style={{ fontSize: 16 }}>📅</span>
                <span style={{ fontSize: 13, fontWeight: 700, color: 'var(--text)' }}>When to recheck</span>
              </div>
              <div style={{ display: 'flex', gap: 8, marginTop: 6 }}>
                {[
                  { color: 'var(--red)', label: 'Iron panel', time: '~2 months', date: 'Jul 2026' },
                  { color: 'var(--sunshine)', label: 'Full panel', time: '~6 months', date: 'Nov 2026' },
                  { color: 'var(--lavender)', label: 'Vit D', time: '~3 months', date: 'Aug 2026' },
                ].map(c => (
                  <div key={c.label} className="recheck-chip">
                    <div style={{ fontSize: 10, fontWeight: 800, color: c.color, textTransform: 'uppercase', letterSpacing: '0.5px', marginBottom: 2 }}>{c.label}</div>
                    <div style={{ fontSize: 12, color: 'var(--text)', fontWeight: 600 }}>{c.time}</div>
                    <div style={{ fontSize: 11, color: 'var(--text2)' }}>{c.date}</div>
                  </div>
                ))}
              </div>
            </div>
          </div>
        </>
      )}

      {/* HRV trend */}
      <div className="section-label">Ring Data · {range}</div>
      <div className="card">
        <div className="card-title">⚡ HRV Trend</div>
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: 6, height: 60, marginBottom: 6 }}>
          {HRV_TREND.map((v, i) => (
            <div key={i} style={{ flex: 1, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 3 }}>
              <div style={{ width: '100%', borderRadius: 4, background: v === Math.max(...HRV_TREND) ? 'var(--sky)' : 'var(--primary-dim)', height: `${(v / maxHrv) * 52}px` }} />
              <span style={{ fontSize: 9, color: 'var(--text2)' }}>{HRV_DAYS[i]}</span>
            </div>
          ))}
        </div>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11, color: 'var(--text2)' }}>
          <span>7-day avg: {Math.round(HRV_TREND.reduce((a,b) => a+b, 0) / HRV_TREND.length)}ms</span>
          <span>Today: {ring.recovery.hrv}ms ↑</span>
        </div>
      </div>

      {/* Sleep by phase */}
      <div className="card">
        <div className="card-title">😴 Sleep quality by phase</div>
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
          {PHASE_SLEEP.map(p => (
            <div key={p.phase} style={{ background: 'var(--bg3)', borderRadius: 10, padding: 10, border: '1px solid var(--border)' }}>
              <div style={{ fontSize: 11, color: 'var(--text2)', marginBottom: 4, fontWeight: 600 }}>{p.phase}</div>
              <div style={{ fontSize: 22, fontWeight: 700, color: p.color }}>{p.score}</div>
              <div style={{ height: 4, borderRadius: 2, background: `${p.color}33`, marginTop: 5 }}>
                <div style={{ height: '100%', borderRadius: 2, background: p.color, width: `${p.score}%` }} />
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* Good day recipe */}
      <div className="section-label">Your Formula</div>
      <div className="recipe-card">
        <div style={{ fontSize: 13, fontWeight: 700, color: 'var(--sunshine)', marginBottom: 3 }}>🏆 What your best days have in common</div>
        <div style={{ fontSize: 11, color: 'var(--text2)', marginBottom: 12 }}>Based on 9 highest-scoring days over 60 days</div>
        {[
          { factor: '😴 Sleep 7h 20m or more', met: true },
          { factor: '🥩 Protein > 80g', met: false },
          { factor: '🏃 Steps > 7,200', met: false },
          { factor: '🌙 Bedtime before 10:45 PM', met: true },
          { factor: '💜 Recovery ≥ 76', met: true },
        ].map(r => (
          <div key={r.factor} className="recipe-row">
            <span style={{ fontSize: 13, color: 'var(--text)' }}>{r.factor}</span>
            <span style={{ fontSize: 13 }}>{r.met ? '✅' : <span style={{ color: 'var(--red)' }}>✗</span>}</span>
          </div>
        ))}
        <div style={{ marginTop: 10, paddingTop: 10, borderTop: '1px solid rgba(253,230,138,0.15)', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: 12, color: 'var(--text2)' }}>Today's formula score</span>
          <span style={{ fontSize: 20, fontWeight: 800, color: 'var(--sunshine)' }}>3<span style={{ fontSize: 13, color: 'var(--text2)', fontWeight: 400 }}> / 5</span></span>
        </div>
      </div>

      {/* Experiments */}
      <div className="section-label">Experiments</div>
      <div className="exp-card">
        <div style={{ fontSize: 13, fontWeight: 700, color: 'var(--text)', marginBottom: 4 }}>🧘 Evening magnesium 400mg</div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
          <div style={{ display: 'flex', gap: 4 }}>
            {Array.from({ length: 7 }).map((_, i) => (
              <div key={i} style={{ width: 8, height: 8, borderRadius: '50%', background: i < 5 ? 'var(--sage)' : 'var(--border)' }} />
            ))}
          </div>
          <span style={{ fontSize: 11, color: 'var(--text2)' }}>Day 5 of 7</span>
        </div>
        <div style={{ display: 'flex', gap: 10 }}>
          {[
            { metric: 'Sleep', val: '+4pts', color: 'var(--sage)' },
            { metric: 'HRV', val: '58ms', color: 'var(--text)' },
          ].map(d => (
            <div key={d.metric} style={{ flex: 1, background: 'var(--card)', borderRadius: 8, padding: '7px 9px' }}>
              <div style={{ fontSize: 10, color: 'var(--text2)', fontWeight: 600, textTransform: 'uppercase', letterSpacing: '0.5px', marginBottom: 3 }}>{d.metric}</div>
              <div style={{ fontSize: 16, fontWeight: 800, color: d.color }}>{d.val}</div>
            </div>
          ))}
        </div>
        <div style={{ marginTop: 10, fontSize: 12, color: 'var(--lavender)' }}>Looking promising — 2 more days for a confident result.</div>
      </div>

      <div className="section-label">Completed</div>
      {EXPERIMENTS_COMPLETED.map(e => (
        <div key={e.name} className="exp-completed">
          <div style={{ fontSize: 13, fontWeight: 700, color: 'var(--text)', marginBottom: 3 }}>{e.name}</div>
          <div style={{ fontSize: 12, color: 'var(--sage)' }}>{e.result}</div>
          <div style={{ fontSize: 11, color: 'var(--text2)', marginTop: 2 }}>{e.detail}</div>
        </div>
      ))}
      <button className="new-exp-btn" onClick={() => setExpOpen(true)}>+ New experiment</button>

      {/* Key patterns */}
      <div className="section-label">Key Patterns</div>
      <div className="card">
        {[
          { icon: '💤', title: 'Sleep swings 26 points across the month', sub: 'Best in week 3 (88), drops in week 4 — worth protecting that window' },
          { icon: '⚡', title: 'HRV climbing for 7 days', sub: '+4ms trend — your body is adapting well to current load' },
          { icon: '🏃', title: 'Wednesday is your most active day', sub: '40%+ above daily average — lighter Thursday may improve recovery' },
        ].map(r => (
          <div key={r.title} className="insight-row">
            <span style={{ fontSize: 20, flexShrink: 0 }}>{r.icon}</span>
            <div>
              <div className="insight-body-title">{r.title}</div>
              <div className="insight-body-sub">{r.sub}</div>
            </div>
          </div>
        ))}
      </div>

      {/* Upload report sheet */}
      {reportOpen && (
        <>
          <div className="sheet-backdrop" onClick={() => setReportOpen(false)} />
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 17, fontWeight: 800, color: 'var(--text)', marginBottom: 4 }}>Upload Health Report</div>
            <div style={{ fontSize: 13, color: 'var(--text2)', marginBottom: 16 }}>AI reads the values automatically, or enter manually.</div>
            <div onClick={() => {}} style={{ border: '2px dashed var(--border)', borderRadius: 14, padding: 20, textAlign: 'center', marginBottom: 16, cursor: 'pointer', background: 'var(--bg3)' }}>
              <div style={{ fontSize: 28, marginBottom: 6 }}>📄</div>
              <div style={{ fontSize: 13, fontWeight: 600, color: 'var(--text)', marginBottom: 3 }}>Tap to upload PDF or image</div>
              <div style={{ fontSize: 11, color: 'var(--text2)' }}>AI reads the values · Supports most lab formats</div>
            </div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 14 }}>
              <div style={{ flex: 1, height: 1, background: 'var(--border)' }} />
              <span style={{ fontSize: 11, color: 'var(--text2)' }}>or enter manually</span>
              <div style={{ flex: 1, height: 1, background: 'var(--border)' }} />
            </div>
            <div style={{ marginBottom: 12 }}>
              <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text2)', marginBottom: 5 }}>Report date</div>
              <input type="date" style={{ width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '10px 12px', color: 'var(--text)', fontSize: 13, fontFamily: 'inherit', outline: 'none' }} />
            </div>
            <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text2)', marginBottom: 8 }}>Lab markers</div>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10, marginBottom: 16 }}>
              {[['Hemoglobin (g/dL)', 'e.g. 12.5'], ['Ferritin (μg/L)', 'e.g. 25'], ['Vitamin D (ng/mL)', 'e.g. 32'], ['B12 (pg/mL)', 'e.g. 450'], ['TSH (mIU/L)', 'e.g. 2.1'], ['HbA1c (%)', 'e.g. 5.4']].map(([label, placeholder]) => (
                <div key={label}>
                  <div style={{ fontSize: 11, color: 'var(--text2)', marginBottom: 4 }}>{label}</div>
                  <input type="number" placeholder={placeholder} style={{ width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 9, padding: '9px 11px', color: 'var(--text)', fontSize: 13, fontFamily: 'inherit', outline: 'none' }} />
                </div>
              ))}
            </div>
            <button onClick={() => setReportOpen(false)} style={{ width: '100%', padding: 13, background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer' }}>Save Report</button>
          </div>
        </>
      )}

      {/* New experiment sheet */}
      {expOpen && (
        <>
          <div className="sheet-backdrop" onClick={() => setExpOpen(false)} />
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 17, fontWeight: 800, color: 'var(--text)', marginBottom: 4 }}>New Experiment</div>
            <div style={{ fontSize: 13, color: 'var(--text2)', marginBottom: 16 }}>Track whether a change moves a metric you care about.</div>
            <input type="text" placeholder="e.g. protein shake after gym..." style={{ width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '10px 12px', color: 'var(--text)', fontSize: 13, marginBottom: 12, fontFamily: 'inherit', outline: 'none' }} />
            <div style={{ fontSize: 12, color: 'var(--text2)', marginBottom: 8, fontWeight: 600 }}>Track its effect on</div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 14 }}>
              {['Sleep score', 'HRV', 'Recovery', 'Energy', 'Steps'].map(m => (
                <div key={m} className="pill">{m}</div>
              ))}
            </div>
            <button onClick={() => setExpOpen(false)} style={{ width: '100%', padding: 13, background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer' }}>Start experiment</button>
          </div>
        </>
      )}
    </div>
  )
}
