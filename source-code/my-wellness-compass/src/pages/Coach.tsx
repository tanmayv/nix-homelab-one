import { useState, useRef, useEffect } from 'react'
import { useUltrahuman } from '../hooks/useUltrahuman'
import { useCycleDay } from '../hooks/useCycleDay'
import { getPhase, PHASE_LABEL } from '../lib/cyclePhase'

type Message = { role: 'ai' | 'user'; text: string }

const INITIAL_MESSAGES: Message[] = [
  { role: 'ai', text: "Good morning! Your HRV is 58ms today — you're recovering well. What's on your mind?" },
  { role: 'user', text: "I've been feeling really tired in the afternoons" },
  { role: 'ai', text: "That tracks — iron came back low in your Feb report, and you're only hitting iron-rich meals about 29% of days. Try adding spinach dal or rajma this week, paired with something with Vit C for 3× absorption. Also worth checking if afternoon fatigue aligns with your cycle week — late luteal tends to hit hard in the afternoon hours." },
]

const QUICK_CHIPS = [
  "How am I doing?",
  "Plan my week",
  "Iron-rich meal ideas",
  "Interpret my ring data",
]

export function Coach() {
  const ring = useUltrahuman()
  const cycleDay = useCycleDay()
  const phase = getPhase(cycleDay)
  const [messages, setMessages] = useState<Message[]>(INITIAL_MESSAGES)
  const [input, setInput] = useState('')
  const bottomRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages])

  function send(text: string) {
    if (!text.trim()) return
    setMessages(prev => [
      ...prev,
      { role: 'user', text },
      { role: 'ai', text: "I'm thinking through that... (AI integration coming soon — the coach will connect to your ring data, cycle phase, and health reports to give personalised guidance.)" },
    ])
    setInput('')
  }

  return (
    <div className="screen">
      <div style={{ paddingTop: 8, marginBottom: 14 }}>
        <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', letterSpacing: '-0.3px' }}>Coach</div>
        <div style={{ fontSize: 12, color: 'var(--text2)', marginTop: 2 }}>Powered by your ring + cycle data</div>
      </div>

      {/* Context strip */}
      <div style={{ background: 'rgba(125,211,252,0.07)', border: '1px solid rgba(125,211,252,0.2)', borderRadius: 12, padding: '10px 12px', marginBottom: 12, display: 'flex', flexWrap: 'wrap', gap: 8 }}>
        {[
          { dot: 'var(--lavender)', text: `Day ${cycleDay} · ${PHASE_LABEL[phase]}` },
          { dot: 'var(--sage)', text: `Recovery ${ring.recovery.score}` },
          { dot: 'var(--sky)', text: `HRV ${ring.recovery.hrv}ms` },
          { dot: 'var(--sunshine)', text: 'Bedtime 10pm' },
        ].map(c => (
          <div key={c.text} style={{ fontSize: 11, color: 'var(--sky)', fontWeight: 600, display: 'flex', alignItems: 'center', gap: 4 }}>
            <div style={{ width: 6, height: 6, borderRadius: '50%', background: c.dot, flexShrink: 0 }} />
            {c.text}
          </div>
        ))}
      </div>

      {/* Chat area */}
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12, marginBottom: 12 }}>
        {messages.map((m, i) => (
          <div key={i} className={`bubble ${m.role === 'ai' ? 'bubble-ai' : 'bubble-user'}`}>{m.text}</div>
        ))}
        <div ref={bottomRef} />
      </div>

      {/* Quick chips */}
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginBottom: 12 }}>
        {QUICK_CHIPS.map(chip => (
          <button key={chip} className="qchip" onClick={() => send(chip)}>{chip}</button>
        ))}
      </div>

      {/* Input */}
      <div style={{ position: 'sticky', bottom: 80, display: 'flex', gap: 8, background: 'var(--bg)', paddingBottom: 4 }}>
        <input
          className="chat-input"
          value={input}
          onChange={e => setInput(e.target.value)}
          onKeyDown={e => e.key === 'Enter' && send(input)}
          placeholder="Ask about your health data..."
        />
        <button onClick={() => send(input)} style={{ width: 40, height: 40, background: 'var(--primary-dim)', border: 'none', borderRadius: '50%', color: '#fff', fontSize: 18, cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>↑</button>
      </div>
    </div>
  )
}
