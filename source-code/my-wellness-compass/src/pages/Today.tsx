import { useState, useEffect } from 'react'
import { useUltrahuman } from '../hooks/useUltrahuman'
import { useCycleDay } from '../hooks/useCycleDay'
import { useLocalStorage } from '../hooks/useLocalStorage'
import { getPhase, PHASE_LABEL, getPhaseColor, getSeedCycling, getNuts } from '../lib/cyclePhase'
import { getTimeStatus, formatCountdown } from '../lib/timeUtils'
import { format } from 'date-fns'

type Intent = 'rest' | 'balance' | 'active'
type WorkMode = 'office' | 'home' | 'out'
type HabitId = 'glasses' | 'journal' | 'read' | 'meditate' | 'sunlight' | 'no_screens'
type SupplementId = 'magnesium' | 'iron' | 'vitd' | 'b12' | 'omega3'
type SkincareId = 'cleanser' | 'toner' | 'vitc' | 'spf'
type MealType = 'breakfast' | 'lunch' | 'dinner' | 'snack'

interface Meal {
  id: number
  name: string
  type: MealType
  icon: string
  // macros
  calories: number
  protein: number       // g
  carbs: number         // g
  fat: number           // g
  saturatedFat: number  // g
  // fiber & sugar
  fiber: number         // g
  sugar: number         // g
  // micronutrients
  iron: number          // mg
  calcium: number       // mg
  vitaminC: number      // mg
  zinc: number          // mg
  sodium: number        // mg
}

function getNutrientGoals(ph: ReturnType<typeof getPhase>) {
  return {
    calories:    1800,
    protein:       90,
    carbs:        220,
    fat:           60,
    saturatedFat:  20,
    fiber:         25,
    sugar:         50,
    iron: ph === 'menstrual' ? 25 : 18,
    calcium:     1000,
    vitaminC:      75,
    zinc:           8,
    sodium:      2300,
  }
}

const MEAL_ICONS: Record<MealType, string> = { breakfast: '🌅', lunch: '☀️', dinner: '🌙', snack: '🍎' }
const MEAL_TYPES: { id: MealType; label: string }[] = [
  { id: 'breakfast', label: 'Breakfast' },
  { id: 'lunch',     label: 'Lunch' },
  { id: 'dinner',    label: 'Dinner' },
  { id: 'snack',     label: 'Snack' },
]

const WORK_MODES: { mode: WorkMode; icon: string; label: string }[] = [
  { mode: 'office', icon: '💼', label: 'Office' },
  { mode: 'home',   icon: '🏠', label: 'WFH' },
  { mode: 'out',    icon: '🌳', label: 'Day off' },
]

const INTENT_CONFIG = {
  rest:    { bg: 'rgba(134,239,172,0.07)', border: 'rgba(134,239,172,0.2)',  color: 'var(--sage)',     icon: '🌿', text: 'Easy pace · light movement · wind down early' },
  balance: { bg: 'rgba(196,181,253,0.07)', border: 'rgba(196,181,253,0.2)',  color: 'var(--lavender)', icon: '⚖️', text: 'Moderate work blocks · stay hydrated · on track' },
  active:  { bg: 'rgba(253,230,138,0.07)', border: 'rgba(253,230,138,0.2)',  color: 'var(--sunshine)', icon: '💪', text: 'Push the workout · 90g protein target · high output' },
}


const WEEK_SCORES = [
  { day: 'M', score: 74, future: false },
  { day: 'T', score: 62, future: false },
  { day: 'W', score: 88, future: false },
  { day: 'T', score: 71, future: false },
  { day: 'F', score: 87, future: false, today: true },
  { day: 'S', score: 80, future: true },
  { day: 'S', score: 75, future: true },
]

const PAUSE_TYPES = [
  { icon: '🧘', label: 'Breathe',  mins: 3 },
  { icon: '🚶', label: 'Walk',     mins: 10 },
  { icon: '🤸', label: 'Stretch',  mins: 15 },
  { icon: '👁️', label: 'Eyes off', mins: 5 },
]

const STRETCH_SEQ = [
  { name: 'Neck rolls',    side: '',      secs: 25, tip: 'Slow circles, both directions' },
  { name: 'Shoulder',      side: 'Left',  secs: 20, tip: 'Arm across chest, hold gently' },
  { name: 'Shoulder',      side: 'Right', secs: 20, tip: 'Arm across chest, hold gently' },
  { name: 'Hip flexor',    side: 'Left',  secs: 28, tip: 'Low lunge, lean softly forward' },
  { name: 'Hip flexor',    side: 'Right', secs: 28, tip: 'Low lunge, lean softly forward' },
  { name: 'Hamstring',     side: 'Left',  secs: 22, tip: 'Reach toward your foot' },
  { name: 'Hamstring',     side: 'Right', secs: 22, tip: 'Reach toward your foot' },
  { name: 'Chest opener',  side: '',      secs: 25, tip: 'Hands behind back, open up' },
  { name: 'Spinal twist',  side: 'Left',  secs: 20, tip: 'Seated twist, breathe into it' },
  { name: 'Spinal twist',  side: 'Right', secs: 20, tip: 'Seated twist, breathe into it' },
  { name: "Child's pose",  side: '',      secs: 35, tip: 'Rest here, breathe deeply' },
]

const HE_INTENTS = [
  { id: 'learn',    emoji: '📖', label: 'Learn',     color: 'var(--sky)' },
  { id: 'exercise', emoji: '🏃', label: 'Move',      color: 'var(--sage)' },
  { id: 'create',   emoji: '🎨', label: 'Create',    color: 'var(--peach)' },
  { id: 'deepwork', emoji: '🧠', label: 'Deep work', color: 'var(--lavender)' },
  { id: 'social',   emoji: '💬', label: 'Connect',   color: 'var(--bubblegum)' },
  { id: 'other',    emoji: '···', label: 'Other',    color: 'var(--text2)' },
]

const HABITS: { id: HabitId; label: string; emoji: string }[] = [
  { id: 'glasses',    label: 'Glasses',         emoji: '👓' },
  { id: 'journal',    label: 'Journal',          emoji: '📓' },
  { id: 'read',       label: 'Read 10 min',      emoji: '📖' },
  { id: 'meditate',   label: 'Meditate',         emoji: '🧘' },
  { id: 'sunlight',   label: 'Morning sunlight', emoji: '🌞' },
  { id: 'no_screens', label: 'No screens 1h',    emoji: '📵' },
]

const QUICK_MEALS: Array<Omit<Meal, 'id' | 'icon'>> = [
  { name: 'Poha',              type: 'breakfast', calories: 250, protein: 5,  carbs: 48, fat: 5,  saturatedFat: 1, fiber: 2,  sugar: 3,  iron: 2, calcium: 20,  vitaminC: 5,  zinc: 1, sodium: 300 },
  { name: 'Upma',              type: 'breakfast', calories: 270, protein: 6,  carbs: 46, fat: 7,  saturatedFat: 1, fiber: 3,  sugar: 2,  iron: 2, calcium: 30,  vitaminC: 3,  zinc: 1, sodium: 350 },
  { name: 'Idli + sambar (3)', type: 'breakfast', calories: 310, protein: 10, carbs: 56, fat: 4,  saturatedFat: 1, fiber: 4,  sugar: 4,  iron: 2, calcium: 40,  vitaminC: 8,  zinc: 1, sodium: 400 },
  { name: 'Eggs (2) + toast',  type: 'breakfast', calories: 320, protein: 18, carbs: 28, fat: 14, saturatedFat: 4, fiber: 2,  sugar: 2,  iron: 2, calcium: 80,  vitaminC: 0,  zinc: 2, sodium: 420 },
  { name: 'Oats + banana',     type: 'breakfast', calories: 350, protein: 10, carbs: 62, fat: 7,  saturatedFat: 2, fiber: 7,  sugar: 18, iron: 3, calcium: 100, vitaminC: 10, zinc: 1, sodium: 80  },
  { name: 'Dal + rice',        type: 'lunch',     calories: 480, protein: 18, carbs: 85, fat: 5,  saturatedFat: 1, fiber: 8,  sugar: 3,  iron: 4, calcium: 60,  vitaminC: 5,  zinc: 2, sodium: 400 },
  { name: 'Roti + sabzi + dal',type: 'lunch',     calories: 450, protein: 14, carbs: 74, fat: 9,  saturatedFat: 2, fiber: 9,  sugar: 5,  iron: 3, calcium: 90,  vitaminC: 18, zinc: 1, sodium: 500 },
  { name: 'Rajma chawal',      type: 'lunch',     calories: 520, protein: 22, carbs: 88, fat: 7,  saturatedFat: 1, fiber: 12, sugar: 5,  iron: 6, calcium: 70,  vitaminC: 8,  zinc: 2, sodium: 480 },
  { name: 'Curd rice',         type: 'lunch',     calories: 360, protein: 10, carbs: 62, fat: 6,  saturatedFat: 2, fiber: 1,  sugar: 8,  iron: 1, calcium: 160, vitaminC: 2,  zinc: 1, sodium: 340 },
  { name: 'Khichdi',           type: 'dinner',    calories: 380, protein: 14, carbs: 68, fat: 5,  saturatedFat: 1, fiber: 6,  sugar: 3,  iron: 3, calcium: 50,  vitaminC: 3,  zinc: 2, sodium: 350 },
  { name: 'Sabzi + 2 chapati', type: 'dinner',    calories: 420, protein: 12, carbs: 72, fat: 9,  saturatedFat: 2, fiber: 8,  sugar: 5,  iron: 3, calcium: 100, vitaminC: 20, zinc: 1, sodium: 480 },
  { name: 'Dal + 2 roti',      type: 'dinner',    calories: 400, protein: 16, carbs: 70, fat: 7,  saturatedFat: 1, fiber: 9,  sugar: 3,  iron: 4, calcium: 70,  vitaminC: 5,  zinc: 2, sodium: 440 },
  { name: 'Mixed nuts (30g)',  type: 'snack',     calories: 180, protein: 5,  carbs: 7,  fat: 16, saturatedFat: 2, fiber: 2,  sugar: 2,  iron: 1, calcium: 30,  vitaminC: 0,  zinc: 1, sodium: 50  },
  { name: 'Banana',            type: 'snack',     calories: 90,  protein: 1,  carbs: 23, fat: 0,  saturatedFat: 0, fiber: 3,  sugar: 14, iron: 0, calcium: 5,   vitaminC: 9,  zinc: 0, sodium: 1   },
  { name: 'Chai + biscuits',   type: 'snack',     calories: 170, protein: 3,  carbs: 27, fat: 6,  saturatedFat: 3, fiber: 1,  sugar: 14, iron: 0, calcium: 80,  vitaminC: 0,  zinc: 0, sodium: 180 },
]

function heHeadline(week: number): string {
  if (week === 2) return "Peak window — what do you want to use it on?"
  if (week === 4) return "Nice surge. Let's channel it gently."
  return "Lovely. What does this energy want to go toward?"
}

function heSuggestion(intent: string, week: number): string {
  if (intent === 'learn') {
    if (week === 2) return "Pick the hardest thing on your list — your brain's primed for it."
    if (week === 4) return "Choose something gentle: a podcast, not a dense textbook."
    return "Block 25 minutes for one focused learning sprint."
  }
  if (intent === 'exercise') {
    if (week === 1) return "Keep it light — a walk or stretch, not a max-effort session."
    if (week === 2) return "Go hard. This is your peak strength window."
    if (week === 4) return "Yoga, mobility, or a slow walk. Honour the lower-output phase."
    return "Pick something you'll enjoy — momentum matters more than intensity."
  }
  if (intent === 'create') {
    if (week === 2) return "Your most original ideas live here. Capture, don't edit yet."
    if (week === 4) return "Let it be messy. Reflective work fits this week."
    return "Set a 30-min timer and just start — perfection later."
  }
  if (intent === 'deepwork') {
    if (week === 2) return "90-minute focus block. Phone in another room. Go."
    if (week === 4) return "Pick admin or detail work — easier to sustain than novel problem-solving."
    return "One task. Timer on. Notifications off."
  }
  if (intent === 'social') {
    if (week === 2) return "Reach out to someone you've been meaning to reconnect with."
    if (week === 4) return "Stick to people who feel safe — you're more sensitive right now."
    return "Quality over quantity — one good conversation is enough."
  }
  return "Give it a clear edge: start time, end time, one outcome."
}

function scoreColor(s: number) {
  if (s >= 80) return 'var(--sage)'
  if (s >= 60) return 'var(--peach)'
  return 'var(--red)'
}

function expectedGlassesByNow(): number {
  const now = new Date()
  const nowMin = now.getHours() * 60 + now.getMinutes()
  const startMin = 7 * 60
  const endMin   = 21 * 60
  if (nowMin <= startMin) return 0
  if (nowMin >= endMin)   return 8
  return ((nowMin - startMin) / (endMin - startMin)) * 8
}

export function Today() {
  const ring = useUltrahuman()
  const cycleDay = useCycleDay()
  const phase = getPhase(cycleDay)
  const seeds = getSeedCycling(phase)
  const nuts  = getNuts(phase)

  const today = format(new Date(), 'EEE, MMM d')
  const hour  = new Date().getHours()
  const logoffStatus  = getTimeStatus(18, 0)
  const bedtimeStatus = getTimeStatus(22, 0)
  const expectedGlasses = expectedGlassesByNow()

  const [workModeIdx, setWorkModeIdx] = useLocalStorage('uw:workMode', 0)
  const [intent, setIntent] = useLocalStorage<Intent | null>(`uw:intent:${format(new Date(), 'yyyy-MM-dd')}`, null)

  const [water, setWater]             = useState(5)
  const [pauses, setPauses]           = useState(1)
  const [freezeOpen, setFreezeOpen]       = useState(false)
  const [breathingActive, setBreathingActive] = useState(false)
  const [breathSeconds, setBreathSeconds]     = useState(0)
  const [stretchActive, setStretchActive]     = useState(false)
  const [stretchTotalSecs, setStretchTotalSecs] = useState(0)

  useEffect(() => {
    if (!breathingActive) { setBreathSeconds(0); return }
    const t = setInterval(() => setBreathSeconds(s => s + 1), 1000)
    return () => clearInterval(t)
  }, [breathingActive])

  useEffect(() => {
    if (!stretchActive) { setStretchTotalSecs(0); return }
    const t = setInterval(() => setStretchTotalSecs(s => s + 1), 1000)
    return () => clearInterval(t)
  }, [stretchActive])

  const currentStretch = (() => {
    let rem = stretchTotalSecs
    for (let i = 0; i < STRETCH_SEQ.length; i++) {
      if (rem < STRETCH_SEQ[i].secs) return { ...STRETCH_SEQ[i], idx: i, countdown: STRETCH_SEQ[i].secs - rem }
      rem -= STRETCH_SEQ[i].secs
    }
    return null
  })()

  const breathPhase = (() => {
    const s = breathSeconds % 16
    if (s < 4)  return { label: 'Inhale',  count: 4  - s, color: 'var(--sky)' }
    if (s < 8)  return { label: 'Hold',    count: 8  - s, color: 'var(--lavender)' }
    if (s < 12) return { label: 'Exhale',  count: 12 - s, color: 'var(--sage)' }
    return             { label: 'Hold',    count: 16 - s, color: 'var(--peach)' }
  })()
  const [heOpen, setHeOpen]               = useState(false)
  const [heIntent, setHeIntent]           = useState('')
  const [heLogged, setHeLogged]   = useState(false)
  const [heDuration, setHeDuration] = useState(25)
  const [mealSheetOpen, setMealSheetOpen] = useState(false)
  const [mealName, setMealName]           = useState('')
  const [mealType, setMealType]           = useState<MealType>('lunch')
  const [mealFields, setMealFields]       = useState({
    calories: '', protein: '', carbs: '', fat: '', saturatedFat: '',
    fiber: '', sugar: '', iron: '', calcium: '', vitaminC: '', zinc: '', sodium: '',
  })
  const [meals, setMeals] = useState<Meal[]>([
    { id: 1, name: 'Oats + banana + almond butter', type: 'breakfast', icon: '🌅',
      calories: 420, protein: 14, carbs: 58, fat: 16, saturatedFat: 2,
      fiber: 7, sugar: 18, iron: 3, calcium: 80, vitaminC: 10, zinc: 2, sodium: 55 },
    { id: 2, name: 'Dal + rice + salad', type: 'lunch', icon: '☀️',
      calories: 480, protein: 22, carbs: 72, fat: 9, saturatedFat: 1,
      fiber: 10, sugar: 5, iron: 6, calcium: 90, vitaminC: 25, zinc: 2, sodium: 380 },
  ])

  const [supps, setSupps] = useState<Record<SupplementId, boolean>>(
    { magnesium: false, iron: true, vitd: true, b12: true, omega3: false }
  )
  const [skincare, setSkincare] = useState<Record<SkincareId, boolean>>(
    { cleanser: true, toner: true, vitc: false, spf: false }
  )
  const [seedLogged, setSeedLogged] = useState([false, false])
  const [habits, setHabits] = useLocalStorage<Record<string, boolean>>(
    `uw:habits:${format(new Date(), 'yyyy-MM-dd')}`, {}
  )
  const [showMacros, setShowMacros] = useState(false)

  const workMode = WORK_MODES[workModeIdx % WORK_MODES.length]
  const caffeineVisible = hour >= 12 && hour < 18

  function pickIntent(v: Intent) { setIntent(v) }

  function saveMeal() {
    if (!mealName.trim()) return
    const n = (k: keyof typeof mealFields) => Math.max(0, parseInt(mealFields[k]) || 0)
    setMeals([...meals, {
      id: Date.now(), name: mealName.trim(), type: mealType, icon: MEAL_ICONS[mealType],
      calories: n('calories'), protein: n('protein'), carbs: n('carbs'),
      fat: n('fat'), saturatedFat: n('saturatedFat'),
      fiber: n('fiber'), sugar: n('sugar'),
      iron: n('iron'), calcium: n('calcium'), vitaminC: n('vitaminC'),
      zinc: n('zinc'), sodium: n('sodium'),
    }])
    setMealName('')
    setMealFields({ calories: '', protein: '', carbs: '', fat: '', saturatedFat: '', fiber: '', sugar: '', iron: '', calcium: '', vitaminC: '', zinc: '', sodium: '' })
    setMealType('lunch')
    setShowMacros(false)
    setMealSheetOpen(false)
  }

  function fillFromQuickMeal(qm: typeof QUICK_MEALS[0]) {
    setMealName(qm.name)
    setMealType(qm.type)
    setMealFields({
      calories:    String(qm.calories),
      protein:     String(qm.protein),
      carbs:       String(qm.carbs),
      fat:         String(qm.fat),
      saturatedFat:String(qm.saturatedFat),
      fiber:       String(qm.fiber),
      sugar:       String(qm.sugar),
      iron:        String(qm.iron),
      calcium:     String(qm.calcium),
      vitaminC:    String(qm.vitaminC),
      zinc:        String(qm.zinc),
      sodium:      String(qm.sodium),
    })
    setShowMacros(false)
  }

  const suppLabels: { id: SupplementId; label: string }[] = [
    { id: 'magnesium', label: 'Magnesium' }, { id: 'iron', label: 'Iron' },
    { id: 'vitd', label: 'Vit D' }, { id: 'b12', label: 'B12' }, { id: 'omega3', label: 'Omega 3' },
  ]
  const skincareLabels: { id: SkincareId; label: string }[] = [
    { id: 'cleanser', label: 'Cleanser' }, { id: 'toner', label: 'Toner' },
    { id: 'vitc', label: 'Vit C Serum' }, { id: 'spf', label: 'SPF 50' },
  ]

  // Wellness score — only things in user's control
  const checkInDone  = intent !== null
  const suppsDone    = Object.values(supps).filter(Boolean).length
  const skincareDone = Object.values(skincare).filter(Boolean).length
  const habitsDone   = HABITS.filter(h => habits[h.id]).length
  const SCORE_CATS = [
    { emoji: '☀️', name: 'Check-in',    pct: checkInDone ? 100 : 0 },
    { emoji: '💧', name: 'Water',        pct: Math.min(100, Math.round(water / 8 * 100)) },
    { emoji: '🍽️', name: 'Food',         pct: Math.min(100, Math.round(meals.length / 3 * 100)) },
    { emoji: '💊', name: 'Supplements',  pct: Math.round(suppsDone / suppLabels.length * 100) },
    { emoji: '🧴', name: 'Skincare',     pct: Math.round(skincareDone / skincareLabels.length * 100) },
    { emoji: '🌿', name: 'Pauses',       pct: Math.min(100, Math.round(pauses / 3 * 100)) },
    { emoji: '✨', name: 'Habits',       pct: Math.round(habitsDone / HABITS.length * 100) },
  ]
  const wellnessScore = Math.round(SCORE_CATS.reduce((s, c) => s + c.pct, 0) / SCORE_CATS.length)
  const verdict = wellnessScore >= 85 ? 'Brilliant — you showed up everywhere'
    : wellnessScore >= 65 ? 'Solid effort — a few more wins to go'
    : wellnessScore >= 40 ? 'Good start — every point counts'
    : 'Start with one thing — the score will follow'
  const verdictColor = wellnessScore >= 85 ? 'var(--sage)'
    : wellnessScore >= 65 ? 'var(--lavender)'
    : wellnessScore >= 40 ? 'var(--peach)'
    : 'var(--text2)'

  const waterBehind  = water < expectedGlasses - 1
  const cycleWeekNum = Math.min(4, Math.ceil(cycleDay / 7))
  const durationOpts = cycleWeekNum === 4 ? [15, 25, 45] : [25, 60, 90]
  const goals = getNutrientGoals(phase)
  const totals = meals.reduce(
    (s, m) => ({
      cal: s.cal + m.calories, pro: s.pro + m.protein, carb: s.carb + m.carbs,
      fat: s.fat + m.fat, satFat: s.satFat + m.saturatedFat,
      fiber: s.fiber + m.fiber, sugar: s.sugar + m.sugar,
      iron: s.iron + m.iron, calcium: s.calcium + m.calcium,
      vitC: s.vitC + m.vitaminC, zinc: s.zinc + m.zinc, sodium: s.sodium + m.sodium,
    }),
    { cal: 0, pro: 0, carb: 0, fat: 0, satFat: 0, fiber: 0, sugar: 0, iron: 0, calcium: 0, vitC: 0, zinc: 0, sodium: 0 }
  )

  return (
    <div className="screen">

      {/* ── Header ─────────────────────────────────────── */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 16, paddingTop: 8 }}>
        <div>
          <div style={{ fontSize: 24, fontWeight: 900, color: 'var(--text)', letterSpacing: '-0.3px' }}>{today}</div>
          <div style={{ fontSize: 12, color: 'var(--text2)', marginTop: 2 }}>
            {hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening'} · <span style={{ color: getPhaseColor(phase) }}>{PHASE_LABEL[phase]}</span>
          </div>
        </div>
        <button onClick={() => setWorkModeIdx((workModeIdx + 1) % WORK_MODES.length)}
          style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 12, padding: '7px 13px', color: 'var(--text)', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>
          {workMode.icon} {workMode.label}
        </button>
      </div>

      {/* ── Intent check-in ────────────────────────────── */}
      {intent === null && (
        <div style={{ background: 'rgba(196,181,253,0.08)', border: '1px solid rgba(196,181,253,0.25)', borderRadius: 14, padding: '12px 14px', marginBottom: 10 }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 9 }}>
            <div style={{ fontSize: 13, fontWeight: 600, color: 'var(--text)' }}>What kind of day do you want?</div>
            <button onClick={() => setIntent('balance')} style={{ background: 'none', border: 'none', color: 'var(--text2)', cursor: 'pointer', fontSize: 18, lineHeight: 1 }}>×</button>
          </div>
          <div style={{ display: 'flex', gap: 7 }}>
            {(['rest', 'balance', 'active'] as Intent[]).map(v => (
              <button key={v} className="intent-btn" onClick={() => pickIntent(v)}>
                {v === 'rest' ? 'Restful 🌿' : v === 'balance' ? 'Balanced ⚖️' : 'Active 💪'}
              </button>
            ))}
          </div>
        </div>
      )}

      {/* ── Preference strip ───────────────────────────── */}
      {intent !== null && (
        <div style={{ display: 'flex', alignItems: 'center', gap: 9, borderRadius: 12, padding: '9px 13px', marginBottom: 10, fontSize: 12, fontWeight: 600, background: INTENT_CONFIG[intent].bg, border: `1px solid ${INTENT_CONFIG[intent].border}`, color: INTENT_CONFIG[intent].color }}>
          <span style={{ fontSize: 16 }}>{INTENT_CONFIG[intent].icon}</span>
          <span>{INTENT_CONFIG[intent].text}</span>
        </div>
      )}


      {/* ── Skin temp ──────────────────────────────────── */}
      <div className="temp-flag">🌡 Skin temp +{ring.recovery.skinTempDelta}°C above baseline — worth monitoring.</div>

      {/* ── Caffeine window ────────────────────────────── */}
      {caffeineVisible && (
        <div className="caffeine-card">
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 7 }}>
            <div style={{ fontSize: 11, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.6px', color: 'var(--text2)' }}>☕ Caffeine window</div>
            <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--sage)' }}>🟢 Open · {formatCountdown(16, 0)} left</div>
          </div>
          <div style={{ height: 6, background: 'var(--bg3)', borderRadius: 3, position: 'relative', marginBottom: 5 }}>
            <div style={{ height: '100%', borderRadius: 3, background: 'linear-gradient(90deg,rgba(253,230,138,0.3),var(--sunshine))', width: '100%' }} />
            <div style={{ position: 'absolute', top: -4, left: '30%', width: 2, height: 14, background: 'rgba(255,255,255,0.25)', borderRadius: 1 }} />
          </div>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 10, color: 'var(--text2)' }}>
            <span>8:45 AM</span><span style={{ color: 'var(--sunshine)', fontWeight: 700 }}>↑ now</span><span>4:00 PM</span>
          </div>
        </div>
      )}

      {/* ── Countdowns ─────────────────────────────────── */}
      <div className="countdown-row">
        <div className={`countdown-card${logoffStatus.elapsed ? ' elapsed' : ''}`}>
          <div className="countdown-num">{logoffStatus.time}</div>
          <div className="countdown-lbl">{logoffStatus.elapsed ? 'Since logoff' : 'To logoff · 6 PM'}</div>
        </div>
        <div className={`countdown-card${bedtimeStatus.elapsed ? ' elapsed' : ''}`}>
          <div className="countdown-num">{bedtimeStatus.time}</div>
          <div className="countdown-lbl">{bedtimeStatus.elapsed ? 'Past bedtime' : 'To bedtime · 10 PM'}</div>
        </div>
      </div>

      {/* ── Wellness Scorecard — things in your control ── */}
      <div className="sc-wrap">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: 4 }}>
          <div>
            <div style={{ fontSize: 11, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.8px', color: 'var(--text2)', marginBottom: 6 }}>💜 Wellness Score</div>
            <div className="sc-score">{wellnessScore}</div>
          </div>
          <div style={{ textAlign: 'right', fontSize: 11, color: 'var(--text2)', marginTop: 4, lineHeight: 1.7 }}>
            <div>HRV {ring.recovery.hrv}ms</div>
            <div>Ring {ring.recovery.score}</div>
          </div>
        </div>
        <div className="sc-bar-track" style={{ marginTop: 8 }}>
          <div className="sc-bar-fill" style={{ width: `${wellnessScore}%` }} />
        </div>
        <div className="sc-verdict" style={{ color: verdictColor }}>{verdict}</div>
        <div className="sc-grid">
          {SCORE_CATS.map(item => (
            <div key={item.name} className="sc-row">
              <span style={{ fontSize: 13, width: 18, textAlign: 'center' }}>{item.emoji}</span>
              <div className="sc-item">
                <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                  <span className="sc-item-name">{item.name}</span>
                  <span className="sc-item-pct" style={{ color: item.pct === 100 ? 'var(--sage)' : undefined }}>
                    {item.pct === 100 ? '✓' : `${item.pct}%`}
                  </span>
                </div>
                <div className="sc-item-bar">
                  <div className="sc-item-fill" style={{ width: `${item.pct}%`, background: item.pct === 100 ? 'rgba(134,239,172,0.7)' : undefined }} />
                </div>
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* ── Weekly energy map ──────────────────────────── */}
      <div className="week-map">
        <div style={{ fontSize: 11, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.8px', color: 'var(--text2)', marginBottom: 12 }}>⚡ Weekly energy map</div>
        <div style={{ display: 'flex', gap: 4 }}>
          {WEEK_SCORES.map((d, i) => (
            <div key={i} className={`wday${d.today ? ' today' : ''}${d.future ? ' future' : ''}`}>
              <div style={{ fontSize: 9, fontWeight: 700, textTransform: 'uppercase', color: d.today ? 'var(--primary)' : 'var(--text2)' }}>{d.day}</div>
              <div className="wday-bar-wrap">
                <div className="wday-bar" style={{ height: `${d.score}%`, background: d.future ? 'var(--border)' : scoreColor(d.score) }} />
              </div>
              <div style={{ fontSize: 10, fontWeight: 700, color: d.future ? 'var(--text2)' : scoreColor(d.score) }}>{d.future ? '—' : d.score}</div>
            </div>
          ))}
        </div>
      </div>

      {/* ── Water + Pauses ─────────────────────────────── */}
      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10, marginBottom: 12 }}>

        {/* Water */}
        <div className="card" style={{ marginBottom: 0 }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 6 }}>
            <div className="card-title" style={{ marginBottom: 0 }}>💧 Water</div>
            <div style={{ display: 'flex', gap: 4 }}>
              <button className="wbtn" onClick={() => setWater(Math.max(0, water - 1))}>−</button>
              <button className="wbtn" onClick={() => setWater(Math.min(8, water + 1))}>+</button>
            </div>
          </div>
          <div style={{ display: 'flex', alignItems: 'flex-end', gap: 3, marginBottom: 8 }}>
            <span style={{ fontSize: 44, fontWeight: 900, letterSpacing: '-1px', lineHeight: 1, color: water >= 8 ? 'var(--sage)' : 'var(--sky)', textShadow: `0 0 18px ${water >= 8 ? 'rgba(134,239,172,0.4)' : 'rgba(125,211,252,0.35)'}` }}>{water}</span>
            <span style={{ fontSize: 13, color: 'var(--text2)', marginBottom: 4 }}>/ 8</span>
          </div>
          <div style={{ position: 'relative', height: 6, background: 'rgba(125,211,252,0.12)', borderRadius: 3, marginBottom: 6 }}>
            <div style={{ height: '100%', borderRadius: 3, background: water >= 8 ? 'var(--sage)' : 'var(--sky)', width: `${Math.min(100, water / 8 * 100)}%`, transition: 'width 0.3s' }} />
            {expectedGlasses > 0 && expectedGlasses < 8 && (
              <div style={{ position: 'absolute', top: -4, left: `${Math.min(96, expectedGlasses / 8 * 100)}%`, width: 2, height: 14, background: 'rgba(255,255,255,0.25)', borderRadius: 1 }} />
            )}
          </div>
          <div style={{ fontSize: 10, color: water >= 8 ? 'var(--sage)' : waterBehind ? 'var(--peach)' : 'var(--text2)' }}>
            {water >= 8 ? '✨ Goal reached' : waterBehind ? 'Behind pace — sip now' : 'On pace'}
          </div>
        </div>

        {/* Pauses */}
        <div className="card" style={{ marginBottom: 0 }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 8 }}>
            <div className="card-title" style={{ marginBottom: 0 }}>🌿 Pauses</div>
            <span style={{ fontSize: 20, fontWeight: 900, color: 'var(--sage)', letterSpacing: '-0.5px' }}>
              {pauses * 15}<span style={{ fontSize: 10, color: 'var(--text2)', fontWeight: 400 }}>/45m</span>
            </span>
          </div>
          <div style={{ display: 'flex', gap: 5, marginBottom: 10 }}>
            {Array.from({ length: 3 }).map((_, i) => (
              <div key={i} className={`pseg${i < pauses ? ' done' : ''}`} />
            ))}
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4,1fr)', gap: 5 }}>
            {PAUSE_TYPES.map(pt => (
              <button key={pt.label} onClick={() => { setPauses(Math.min(3, pauses + 1)); if (pt.label === 'Stretch') setStretchActive(true) }}
                style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 9, padding: '7px 4px', cursor: 'pointer', textAlign: 'center' }}>
                <div style={{ fontSize: 16 }}>{pt.icon}</div>
                <div style={{ fontSize: 9, color: 'var(--text2)', marginTop: 2 }}>{pt.mins}m</div>
              </button>
            ))}
          </div>
        </div>
      </div>

      {/* ── Nutrition ──────────────────────────────────── */}
      <div className="card">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 10 }}>
          <div className="card-title" style={{ marginBottom: 0 }}>🍽️ Nutrition</div>
          <div style={{ fontSize: 11, color: 'var(--text2)' }}>{meals.length} meal{meals.length !== 1 ? 's' : ''}</div>
        </div>

        {/* Meals logged bar */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-end', marginBottom: 5 }}>
          <div style={{ display: 'flex', alignItems: 'flex-end', gap: 4 }}>
            <span style={{ fontSize: 36, fontWeight: 900, letterSpacing: '-1px', lineHeight: 1, color: meals.length >= 3 ? 'var(--sage)' : 'var(--lavender)', textShadow: '0 0 18px rgba(196,181,253,0.3)' }}>{meals.length}</span>
            <span style={{ fontSize: 13, color: 'var(--text2)', marginBottom: 4 }}>/ 3 meals</span>
          </div>
          <span style={{ fontSize: 11, color: 'var(--text2)', marginBottom: 4 }}>{totals.cal} kcal</span>
        </div>
        <div style={{ height: 5, background: 'rgba(196,181,253,0.12)', borderRadius: 3, marginBottom: 14 }}>
          <div style={{ height: '100%', borderRadius: 3, background: meals.length >= 3 ? 'var(--sage)' : 'var(--lavender)', width: `${Math.min(100, Math.round(meals.length / 3 * 100))}%`, transition: 'width 0.3s' }} />
        </div>

        {/* Macros */}
        <div style={{ fontSize: 10, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.6px', color: 'var(--text2)', marginBottom: 8 }}>Macros</div>
        {[
          { label: 'Protein', val: totals.pro,  goal: goals.protein, unit: 'g', color: 'var(--sky)' },
          { label: 'Carbs',   val: totals.carb, goal: goals.carbs,   unit: 'g', color: 'var(--lavender)' },
          { label: 'Fat',     val: totals.fat,  goal: goals.fat,     unit: 'g', color: 'var(--sunshine)' },
          { label: 'Fiber',   val: totals.fiber,goal: goals.fiber,   unit: 'g', color: 'var(--sage)' },
        ].map(n => (
          <div key={n.label} className="pr">
            <span className="pr-lbl">{n.label}</span>
            <div className="pr-track"><div className="pr-fill" style={{ width: `${Math.min(100, Math.round(n.val / n.goal * 100))}%`, background: n.color }} /></div>
            <span className="pr-val">{n.val}/{n.goal}{n.unit}</span>
          </div>
        ))}

        {/* Micronutrients */}
        <div style={{ fontSize: 10, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.6px', color: 'var(--text2)', margin: '12px 0 8px' }}>
          Micronutrients {phase === 'menstrual' && <span style={{ color: 'var(--peach)', fontWeight: 600 }}>· Iron goal ↑ (period)</span>}
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginBottom: 12 }}>
          {[
            { label: 'Iron',      val: totals.iron,    goal: goals.iron,    unit: 'mg', color: 'var(--peach)' },
            { label: 'Calcium',   val: totals.calcium, goal: goals.calcium, unit: 'mg', color: 'var(--sky)' },
            { label: 'Vitamin C', val: totals.vitC,    goal: goals.vitaminC,unit: 'mg', color: 'var(--sunshine)' },
            { label: 'Zinc',      val: totals.zinc,    goal: goals.zinc,    unit: 'mg', color: 'var(--sage)' },
          ].map(n => {
            const pct = Math.min(100, Math.round(n.val / n.goal * 100))
            const sc  = pct >= 70 ? 'var(--sage)' : pct >= 40 ? 'var(--sunshine)' : 'var(--red)'
            return (
              <div key={n.label} style={{ background: 'var(--bg3)', borderRadius: 10, padding: '8px 10px' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: 4 }}>
                  <span style={{ fontSize: 11, color: 'var(--text2)', fontWeight: 600 }}>{n.label}</span>
                  <span style={{ fontSize: 11, fontWeight: 700, color: sc }}>{pct}%</span>
                </div>
                <div style={{ height: 4, background: 'rgba(255,255,255,0.07)', borderRadius: 2 }}>
                  <div style={{ height: '100%', borderRadius: 2, background: n.color, width: `${pct}%`, transition: 'width 0.3s' }} />
                </div>
                <div style={{ fontSize: 10, color: 'var(--text2)', marginTop: 4 }}>{n.val}/{n.goal}{n.unit}</div>
              </div>
            )
          })}
        </div>

        {/* To limit */}
        <div style={{ fontSize: 10, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.6px', color: 'var(--text2)', marginBottom: 8 }}>To limit</div>
        <div style={{ display: 'flex', gap: 8, marginBottom: 12 }}>
          {[
            { label: 'Sugar',   val: totals.sugar,  goal: goals.sugar,       unit: 'g',  over: totals.sugar  > goals.sugar },
            { label: 'Sodium',  val: totals.sodium, goal: goals.sodium,      unit: 'mg', over: totals.sodium > goals.sodium },
            { label: 'Sat fat', val: totals.satFat, goal: goals.saturatedFat,unit: 'g',  over: totals.satFat > goals.saturatedFat },
          ].map(n => (
            <div key={n.label} style={{ flex: 1, background: n.over ? 'rgba(248,113,113,0.08)' : 'var(--bg3)', border: `1px solid ${n.over ? 'rgba(248,113,113,0.25)' : 'var(--border)'}`, borderRadius: 9, padding: '7px 9px', textAlign: 'center' }}>
              <div style={{ fontSize: 10, color: 'var(--text2)' }}>{n.label}</div>
              <div style={{ fontSize: 15, fontWeight: 700, color: n.over ? 'var(--red)' : 'var(--text)', margin: '2px 0' }}>{n.val}</div>
              <div style={{ fontSize: 9, color: 'var(--text2)' }}>/{n.goal}{n.unit}</div>
            </div>
          ))}
        </div>

        {/* Smart insight */}
        {(() => {
          const msg =
            totals.calcium < goals.calcium * 0.4 ? '⚠ Calcium low — add paneer, milk, or sesame seeds at your next meal.' :
            totals.iron    < goals.iron    * 0.5 ? '⚠ Iron low — pair rajma or spinach with Vit C for 3× absorption.' :
            totals.vitC    < goals.vitaminC * 0.4 ? '⚠ Vitamin C low — try citrus, capsicum, or tomatoes at dinner.' :
            totals.pro     < goals.protein  * 0.4 ? '⚠ Protein behind — add eggs, dal, or curd to your next meal.' :
            null
          return msg ? (
            <div style={{ background: 'rgba(248,113,113,0.07)', border: '1px solid rgba(248,113,113,0.18)', borderRadius: 8, padding: '7px 10px', marginBottom: 10, fontSize: 11, color: 'var(--red)', lineHeight: 1.4 }}>{msg}</div>
          ) : null
        })()}

        {/* Meal list */}
        {meals.map(m => (
          <div key={m.id} className="meal-row">
            <div style={{ color: 'var(--text)', fontSize: 13, flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{m.icon} {m.name}</div>
            <div style={{ display: 'flex', gap: 4, flexShrink: 0, alignItems: 'center' }}>
              {m.calories > 0 && <span style={{ fontSize: 9, color: 'var(--text2)' }}>{m.calories}k</span>}
              {m.protein   > 0 && <span style={{ fontSize: 9, padding: '2px 5px', borderRadius: 6, background: 'rgba(125,211,252,0.1)',  color: 'var(--sky)',      fontWeight: 600 }}>P{m.protein}</span>}
              {m.carbs     > 0 && <span style={{ fontSize: 9, padding: '2px 5px', borderRadius: 6, background: 'rgba(196,181,253,0.1)',  color: 'var(--lavender)', fontWeight: 600 }}>C{m.carbs}</span>}
              {m.iron      > 0 && <span style={{ fontSize: 9, padding: '2px 5px', borderRadius: 6, background: 'rgba(253,186,116,0.1)',  color: 'var(--peach)',    fontWeight: 600 }}>Fe{m.iron}</span>}
            </div>
          </div>
        ))}
        <button className="add-btn" onClick={() => setMealSheetOpen(true)}>+ Add meal</button>
      </div>

      {/* ── Supplements ────────────────────────────────── */}
      <div className="card">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 10 }}>
          <div className="card-title" style={{ marginBottom: 0 }}>💊 Supplements</div>
          <div style={{ fontSize: 10, fontWeight: 600, color: getPhaseColor(phase), background: `${getPhaseColor(phase)}1a`, border: `1px solid ${getPhaseColor(phase)}40`, borderRadius: 6, padding: '2px 7px' }}>
            {PHASE_LABEL[phase]} · Day {cycleDay}
          </div>
        </div>
        <div style={{ display: 'flex', gap: 6, marginBottom: 12, flexWrap: 'nowrap', overflowX: 'auto' }}>
          {suppLabels.map(s => (
            <div key={s.id}
              onClick={() => setSupps({ ...supps, [s.id]: !supps[s.id] })}
              style={{ display: 'flex', alignItems: 'center', gap: 4, flexShrink: 0, background: supps[s.id] ? 'rgba(134,239,172,0.1)' : 'var(--bg3)', border: `1px solid ${supps[s.id] ? 'rgba(134,239,172,0.5)' : 'var(--border)'}`, borderRadius: 20, padding: '4px 10px', fontSize: 11, color: supps[s.id] ? 'var(--sage)' : 'var(--text2)', cursor: 'pointer', transition: 'all 0.18s', userSelect: 'none' }}>
              <span style={{ fontSize: 10 }}>{supps[s.id] ? '✓' : '○'}</span>{s.label}
            </div>
          ))}
        </div>
        {/* Seed cycling */}
        <div style={{ borderTop: '1px solid var(--border)', paddingTop: 10, marginBottom: 10 }}>
          <div style={{ fontSize: 10, fontWeight: 800, textTransform: 'uppercase', letterSpacing: '0.8px', color: 'var(--text2)', marginBottom: 8 }}>🌱 Seed Cycling</div>
          <div style={{ display: 'flex', gap: 8 }}>
            {seeds.seeds.map((seed, i) => (
              <div key={seed} style={{ flex: 1, background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '9px 11px' }}>
                <div style={{ fontSize: 13, fontWeight: 700, color: 'var(--text)' }}>{seed}</div>
                <div style={{ fontSize: 11, color: 'var(--text2)', marginBottom: 6 }}>{seeds.notes[i]}</div>
                <div onClick={() => { const n = [...seedLogged]; n[i] = !n[i]; setSeedLogged(n) }}
                  style={{ fontSize: 11, color: seedLogged[i] ? 'var(--text2)' : 'var(--sage)', cursor: 'pointer', fontWeight: 600 }}>
                  {seedLogged[i] ? '✓ Logged' : '○ Log today'}
                </div>
              </div>
            ))}
          </div>
        </div>
        {/* Nuts */}
        <div style={{ borderTop: '1px solid var(--border)', paddingTop: 10 }}>
          <div style={{ fontSize: 10, fontWeight: 800, textTransform: 'uppercase', letterSpacing: '0.8px', color: 'var(--text2)', marginBottom: 8 }}>🥜 Nuts</div>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
            {nuts.map(n => (
              <div key={n.name} style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 8, padding: '5px 10px', fontSize: 12, color: 'var(--text)' }}>
                {n.name} <span style={{ color: 'var(--text2)', fontSize: 11 }}>· {n.benefit}</span>
              </div>
            ))}
          </div>
        </div>
      </div>

      {/* ── Skincare ───────────────────────────────────── */}
      <div className="card">
        <div className="card-title">🧴 Skincare · AM</div>
        <div className="pill-row">
          {skincareLabels.map(s => (
            <div key={s.id} className={`pill${skincare[s.id] ? ' checked-pink' : ''}`} onClick={() => setSkincare({ ...skincare, [s.id]: !skincare[s.id] })}>
              {skincare[s.id] ? '✓' : '○'} {s.label}
            </div>
          ))}
        </div>
      </div>

      {/* ── Daily Habits ───────────────────────────────── */}
      <div className="card">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12 }}>
          <div className="card-title" style={{ marginBottom: 0 }}>✨ Daily Habits</div>
          <div style={{ fontSize: 11, fontWeight: 700, color: habitsDone >= HABITS.length ? 'var(--sage)' : 'var(--text2)' }}>
            {habitsDone} / {HABITS.length}
          </div>
        </div>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
          {HABITS.map(h => {
            const done = !!habits[h.id]
            return (
              <div key={h.id}
                onClick={() => setHabits({ ...habits, [h.id]: !done })}
                style={{ display: 'flex', alignItems: 'center', gap: 5, background: done ? 'rgba(134,239,172,0.1)' : 'var(--bg3)', border: `1px solid ${done ? 'rgba(134,239,172,0.5)' : 'var(--border)'}`, borderRadius: 20, padding: '6px 12px', fontSize: 12, color: done ? 'var(--sage)' : 'var(--text2)', cursor: 'pointer', transition: 'all 0.18s', userSelect: 'none' }}>
                <span style={{ fontSize: 14 }}>{h.emoji}</span>
                <span style={{ fontWeight: done ? 600 : 500, textDecoration: done ? 'line-through' : 'none', opacity: done ? 0.7 : 1 }}>{h.label}</span>
                {done && <span style={{ fontSize: 10, fontWeight: 800 }}>✓</span>}
              </div>
            )
          })}
        </div>
      </div>

      {/* ── FABs ───────────────────────────────────────── */}
      <div className="fab-wrap">
        <button className="fab fab-great" onClick={() => setHeOpen(true)}><span>✨</span> Feeling great</button>
        <button className="fab fab-toomuch" onClick={() => setFreezeOpen(true)}><span>🆘</span> Too much</button>
      </div>

      {/* ── Freeze overlay ─────────────────────────────── */}
      {freezeOpen && (
        <div className="freeze-overlay">
          {!breathingActive ? (
            <>
              <div style={{ fontSize: 52, marginBottom: 16 }}>🌊</div>
              <div style={{ fontSize: 22, fontWeight: 800, color: 'var(--text)', marginBottom: 10 }}>It's okay to pause.</div>
              <div style={{ fontSize: 14, color: 'var(--text2)', lineHeight: 1.6, marginBottom: 24, maxWidth: 280 }}>You've hit your limit and that's valid. Nothing needs your attention right now except you.</div>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 10, width: '100%', maxWidth: 280 }}>
                <button onClick={() => setFreezeOpen(false)} style={{ padding: 13, background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer' }}>I'm feeling better now</button>
                <button onClick={() => setBreathingActive(true)} style={{ padding: 13, background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 12, color: 'var(--text2)', fontSize: 14, fontWeight: 600, cursor: 'pointer' }}>🧘 Box breathing</button>
              </div>
              <div onClick={() => setFreezeOpen(false)} style={{ marginTop: 16, fontSize: 13, color: 'var(--sky)', cursor: 'pointer' }}>Dismiss</div>
            </>
          ) : (
            <>
              <div style={{ fontSize: 13, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '1px', color: 'var(--text2)', marginBottom: 28 }}>Box Breathing · 4-4-4-4</div>
              {/* key resets CSS animation each time breathing starts */}
              <div className="breath-circle" key={breathSeconds === 0 ? 'reset' : 'running'}>
                <div>
                  <div style={{ fontSize: 46, fontWeight: 900, color: breathPhase.color, lineHeight: 1, letterSpacing: '-2px' }}>{breathPhase.count}</div>
                  <div style={{ fontSize: 13, fontWeight: 700, color: breathPhase.color, textTransform: 'uppercase', letterSpacing: '1.5px', marginTop: 4, opacity: 0.85 }}>{breathPhase.label}</div>
                </div>
              </div>
              <div style={{ fontSize: 12, color: 'var(--text2)', marginTop: 28, marginBottom: 24, lineHeight: 1.6 }}>
                Inhale · Hold · Exhale · Hold<br />4 seconds each
              </div>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 10, width: '100%', maxWidth: 280 }}>
                <button onClick={() => { setBreathingActive(false); setFreezeOpen(false) }} style={{ padding: 13, background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer' }}>I'm feeling better</button>
                <button onClick={() => setBreathingActive(false)} style={{ padding: 11, background: 'none', border: 'none', color: 'var(--text2)', fontSize: 13, cursor: 'pointer' }}>← Back</button>
              </div>
            </>
          )}
        </div>
      )}

      {/* ── Stretch overlay ────────────────────────────── */}
      {stretchActive && (
        <div className="freeze-overlay">
          {/* Progress dots */}
          <div style={{ position: 'absolute', top: 24, left: 0, right: 0, display: 'flex', gap: 4, padding: '0 24px' }}>
            {STRETCH_SEQ.map((_, i) => (
              <div key={i} style={{ flex: 1, height: 3, borderRadius: 2, background: currentStretch ? (i < currentStretch.idx ? 'var(--sage)' : i === currentStretch.idx ? 'rgba(134,239,172,0.55)' : 'var(--border)') : 'var(--sage)' }} />
            ))}
          </div>

          {currentStretch ? (
            <>
              <div style={{ fontSize: 12, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '1px', color: 'var(--text2)', marginBottom: 24 }}>
                {currentStretch.idx + 1} / {STRETCH_SEQ.length}
              </div>
              <div className="stretch-circle" key={currentStretch.idx}>
                <div style={{ textAlign: 'center' }}>
                  <div style={{ fontSize: 46, fontWeight: 900, color: 'var(--sage)', lineHeight: 1, letterSpacing: '-2px' }}>{currentStretch.countdown}</div>
                  <div style={{ fontSize: 10, fontWeight: 600, color: 'rgba(134,239,172,0.6)', textTransform: 'uppercase', letterSpacing: '1px', marginTop: 4 }}>secs</div>
                </div>
              </div>
              <div style={{ marginTop: 24, marginBottom: 6, textAlign: 'center' }}>
                <div style={{ fontSize: 20, fontWeight: 800, color: 'var(--text)' }}>
                  {currentStretch.name}{currentStretch.side ? ` · ${currentStretch.side}` : ''}
                </div>
                <div style={{ fontSize: 13, color: 'var(--text2)', marginTop: 6, lineHeight: 1.5 }}>{currentStretch.tip}</div>
              </div>
              <button onClick={() => setStretchActive(false)}
                style={{ marginTop: 32, padding: '10px 28px', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 12, color: 'var(--text2)', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>
                Stop
              </button>
            </>
          ) : (
            <>
              <div style={{ fontSize: 52, marginBottom: 16 }}>🌿</div>
              <div style={{ fontSize: 22, fontWeight: 800, color: 'var(--text)', marginBottom: 10 }}>All done.</div>
              <div style={{ fontSize: 14, color: 'var(--text2)', lineHeight: 1.6, marginBottom: 28 }}>Nice work — that's your body thanking you.</div>
              <button onClick={() => setStretchActive(false)}
                style={{ padding: '13px 36px', background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 14, fontWeight: 700, cursor: 'pointer' }}>
                Done
              </button>
            </>
          )}
        </div>
      )}

      {/* ── High energy sheet — original intents + cycle-aware suggestions ── */}
      {heOpen && (
        <>
          <div className="sheet-backdrop" onClick={() => { setHeOpen(false); setHeIntent(''); setHeLogged(false) }} />
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 18, fontWeight: 800, color: 'var(--text)', marginBottom: 4 }}>✨ {heHeadline(cycleWeekNum)}</div>
            <div style={{ fontSize: 13, color: 'var(--text2)', marginBottom: 16, lineHeight: 1.4 }}>Capturing it makes it more likely you'll actually use it.</div>

            {!heLogged ? (
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginBottom: 16 }}>
                {HE_INTENTS.map(opt => (
                  <button key={opt.id} onClick={() => { setHeIntent(opt.id); setHeLogged(true) }}
                    style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '12px 14px', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 14, cursor: 'pointer', textAlign: 'left' }}>
                    <span style={{ fontSize: 22, width: 32, height: 32, borderRadius: '50%', background: `${opt.color}22`, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>{opt.emoji}</span>
                    <span style={{ fontSize: 13, fontWeight: 600, color: 'var(--text)' }}>{opt.label}</span>
                  </button>
                ))}
              </div>
            ) : (
              <>
                <div style={{ background: 'rgba(134,239,172,0.08)', border: '1px solid rgba(134,239,172,0.25)', borderRadius: 12, padding: '12px 14px', marginBottom: 16 }}>
                  <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--sage)', marginBottom: 4 }}>✓ Logged — {HE_INTENTS.find(i => i.id === heIntent)?.label}</div>
                  <div style={{ fontSize: 13, color: 'var(--text)', lineHeight: 1.5 }}>{heSuggestion(heIntent, cycleWeekNum)}</div>
                </div>
                <div style={{ marginBottom: 16 }}>
                  <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text2)', marginBottom: 8 }}>⏱ Pick a focus block</div>
                  <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3,1fr)', gap: 8 }}>
                    {durationOpts.map(mins => (
                      <button key={mins} onClick={() => setHeDuration(mins)}
                        style={{ padding: '10px 4px', background: heDuration === mins ? 'rgba(253,230,138,0.12)' : 'var(--bg3)', border: `1px solid ${heDuration === mins ? 'rgba(253,230,138,0.4)' : 'var(--border)'}`, borderRadius: 12, cursor: 'pointer', textAlign: 'center' }}>
                        <div style={{ fontSize: 18, fontWeight: 800, color: heDuration === mins ? 'var(--sunshine)' : 'var(--text)' }}>{mins}</div>
                        <div style={{ fontSize: 10, color: 'var(--text2)', textTransform: 'uppercase', letterSpacing: '0.5px' }}>min</div>
                      </button>
                    ))}
                  </div>
                </div>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button onClick={() => { setHeIntent(''); setHeLogged(false) }}
                    style={{ flex: 1, padding: 11, background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 12, color: 'var(--text2)', fontSize: 13, fontWeight: 600, cursor: 'pointer' }}>Pick another</button>
                  <button onClick={() => { setHeOpen(false); setHeIntent(''); setHeLogged(false) }}
                    style={{ flex: 1, padding: 11, background: 'var(--primary-dim)', border: 'none', borderRadius: 12, color: '#fff', fontSize: 13, fontWeight: 700, cursor: 'pointer' }}>▶ Start {heDuration}m</button>
                </div>
              </>
            )}
          </div>
        </>
      )}

      {/* ── Meal sheet ─────────────────────────────────── */}
      {mealSheetOpen && (
        <>
          <div className="sheet-backdrop" onClick={() => setMealSheetOpen(false)} />
          <div className="bottom-sheet">
            <div className="sheet-handle" />
            <div style={{ fontSize: 17, fontWeight: 800, color: 'var(--text)', marginBottom: 12 }}>Log a meal</div>

            {/* Quick suggestions */}
            <div style={{ fontSize: 11, fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.7px', color: 'var(--text2)', marginBottom: 8 }}>Quick add</div>
            <div style={{ display: 'flex', gap: 7, overflowX: 'auto', paddingBottom: 4, marginBottom: 14 }}>
              {QUICK_MEALS.filter(qm => qm.type === mealType).map(qm => (
                <button key={qm.name} onClick={() => fillFromQuickMeal(qm)}
                  style={{ flexShrink: 0, padding: '7px 13px', borderRadius: 20, border: `1px solid ${mealName === qm.name ? 'var(--primary)' : 'var(--border)'}`, background: mealName === qm.name ? 'rgba(167,139,250,0.15)' : 'var(--bg2)', color: mealName === qm.name ? 'var(--primary)' : 'var(--text2)', fontSize: 12, fontWeight: 500, cursor: 'pointer', fontFamily: 'inherit', whiteSpace: 'nowrap', transition: 'all 0.15s' }}>
                  {qm.name}
                </button>
              ))}
            </div>

            <input
              autoFocus
              value={mealName}
              onChange={e => { setMealName(e.target.value); setShowMacros(true) }}
              placeholder="Or type a custom meal…"
              style={{ width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '11px 13px', color: 'var(--text)', fontSize: 14, fontFamily: 'inherit', outline: 'none', marginBottom: 12 }}
            />

            {/* Meal type */}
            <div style={{ display: 'flex', gap: 7, marginBottom: 14 }}>
              {MEAL_TYPES.map(t => (
                <button key={t.id} onClick={() => setMealType(t.id)}
                  style={{ flex: 1, padding: '8px 4px', borderRadius: 10, border: `1px solid ${mealType === t.id ? 'var(--primary)' : 'var(--border)'}`, background: mealType === t.id ? 'rgba(167,139,250,0.15)' : 'var(--bg3)', color: mealType === t.id ? 'var(--primary)' : 'var(--text2)', fontSize: 11, fontWeight: 600, cursor: 'pointer', textAlign: 'center', fontFamily: 'inherit' }}>
                  {MEAL_ICONS[t.id]}<br />{t.label}
                </button>
              ))}
            </div>

            {/* Nutrient summary when quick meal selected */}
            {mealName && !showMacros && mealFields.calories && (
              <div style={{ background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 10, padding: '10px 12px', marginBottom: 10, display: 'flex', gap: 14, alignItems: 'center' }}>
                <div style={{ flex: 1 }}>
                  <div style={{ fontSize: 11, color: 'var(--text2)', marginBottom: 3 }}>Auto-filled from suggestion</div>
                  <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap' }}>
                    {[
                      { label: `${mealFields.calories} kcal`, color: 'var(--lavender)' },
                      { label: `P ${mealFields.protein}g`,    color: 'var(--sky)' },
                      { label: `C ${mealFields.carbs}g`,      color: 'var(--sunshine)' },
                      { label: `F ${mealFields.fat}g`,        color: 'var(--peach)' },
                    ].map(b => (
                      <span key={b.label} style={{ fontSize: 11, fontWeight: 700, color: b.color }}>{b.label}</span>
                    ))}
                  </div>
                </div>
                <button onClick={() => setShowMacros(true)}
                  style={{ fontSize: 11, color: 'var(--primary)', background: 'none', border: 'none', cursor: 'pointer', fontFamily: 'inherit', fontWeight: 600, whiteSpace: 'nowrap' }}>
                  ✏️ Edit
                </button>
              </div>
            )}

            {/* Macros — shown when typing custom meal or editing */}
            {showMacros && (
              <>
                <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text2)', marginBottom: 8 }}>Macros <span style={{ fontWeight: 400 }}>(optional)</span></div>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginBottom: 14 }}>
                  {([
                    { key: 'calories',    label: 'Calories',  unit: 'kcal', color: 'var(--lavender)' },
                    { key: 'protein',     label: 'Protein',   unit: 'g',    color: 'var(--sky)' },
                    { key: 'carbs',       label: 'Carbs',     unit: 'g',    color: 'var(--lavender)' },
                    { key: 'fat',         label: 'Fat',       unit: 'g',    color: 'var(--sunshine)' },
                    { key: 'fiber',       label: 'Fiber',     unit: 'g',    color: 'var(--sage)' },
                    { key: 'sugar',       label: 'Sugar',     unit: 'g',    color: 'var(--bubblegum)' },
                    { key: 'iron',        label: 'Iron',      unit: 'mg',   color: 'var(--peach)' },
                    { key: 'calcium',     label: 'Calcium',   unit: 'mg',   color: 'var(--sky)' },
                    { key: 'vitaminC',    label: 'Vitamin C', unit: 'mg',   color: 'var(--sunshine)' },
                    { key: 'sodium',      label: 'Sodium',    unit: 'mg',   color: 'var(--text2)' },
                  ] as { key: keyof typeof mealFields; label: string; unit: string; color: string }[]).map(f => (
                    <div key={f.key}>
                      <div style={{ fontSize: 10, color: f.color, fontWeight: 600, marginBottom: 4 }}>{f.label} <span style={{ color: 'var(--text2)', fontWeight: 400 }}>({f.unit})</span></div>
                      <input type="number" min="0" value={mealFields[f.key]}
                        onChange={e => setMealFields({ ...mealFields, [f.key]: String(Math.max(0, parseInt(e.target.value) || 0)) })}
                        placeholder="0"
                        style={{ width: '100%', background: 'var(--bg3)', border: '1px solid var(--border)', borderRadius: 9, padding: '9px 11px', color: 'var(--text)', fontSize: 14, fontFamily: 'inherit', outline: 'none' }} />
                    </div>
                  ))}
                </div>
              </>
            )}

            <button onClick={saveMeal} disabled={!mealName.trim()}
              style={{ width: '100%', padding: 13, background: mealName.trim() ? 'var(--primary-dim)' : 'var(--bg3)', border: 'none', borderRadius: 12, color: mealName.trim() ? '#fff' : 'var(--text2)', fontSize: 14, fontWeight: 700, cursor: mealName.trim() ? 'pointer' : 'default', transition: 'all 0.2s', fontFamily: 'inherit' }}>
              Save meal
            </button>
          </div>
        </>
      )}
    </div>
  )
}
