export type Phase = 'menstrual' | 'follicular' | 'ovulation' | 'earlyLuteal' | 'lateLuteal'

export function getPhase(day: number): Phase {
  if (day <= 5) return 'menstrual'
  if (day <= 13) return 'follicular'
  if (day <= 16) return 'ovulation'
  if (day <= 22) return 'earlyLuteal'
  return 'lateLuteal'
}

export const PHASE_LABEL: Record<Phase, string> = {
  menstrual: 'Menstrual',
  follicular: 'Follicular',
  ovulation: 'Ovulation',
  earlyLuteal: 'Early Luteal',
  lateLuteal: 'Late Luteal',
}

export function getPhaseColor(phase: Phase): string {
  const map: Record<Phase, string> = {
    menstrual: 'var(--red)',
    follicular: 'var(--lavender)',
    ovulation: 'var(--sunshine)',
    earlyLuteal: 'var(--sage)',
    lateLuteal: 'var(--peach)',
  }
  return map[phase]
}

export function getSeedCycling(phase: Phase) {
  if (phase === 'menstrual' || phase === 'follicular') {
    return {
      seeds: ['Flax seeds', 'Pumpkin seeds'],
      notes: ['1 tbsp · balances estrogen', '1 tbsp · zinc + iron'],
      nextSwitch: 'Switches to sesame + sunflower at ovulation (day 14)',
    }
  }
  return {
    seeds: ['Sesame seeds', 'Sunflower seeds'],
    notes: ['1 tbsp · supports progesterone', '1 tbsp · vit E + selenium'],
    nextSwitch: 'Switches to flax + pumpkin at next cycle (day 1)',
  }
}

export function getNuts(phase: Phase) {
  if (phase === 'menstrual') return [{ name: 'Walnuts', benefit: 'omega 3' }, { name: 'Almonds', benefit: 'vit E' }]
  if (phase === 'follicular') return [{ name: 'Cashews', benefit: 'zinc' }, { name: 'Almonds', benefit: 'vit E' }, { name: 'Walnuts', benefit: 'omega 3' }]
  if (phase === 'ovulation') return [{ name: 'Cashews', benefit: 'zinc' }, { name: 'Hazelnuts', benefit: 'folate' }]
  return [{ name: 'Almonds', benefit: 'vit E' }, { name: 'Brazil nuts', benefit: 'selenium' }]
}

export function getPhaseMeals(phase: Phase): { title: string; sub: string } {
  const map: Record<Phase, { title: string; sub: string }> = {
    menstrual: { title: 'Warm, iron-rich foods', sub: 'Dal, leafy greens, dates, ginger tea' },
    follicular: { title: 'Light, energising meals', sub: 'Salads, sprouts, eggs, fermented foods' },
    ovulation: { title: 'Raw + anti-inflammatory', sub: 'Fresh fruit, flaxseed, fibre-rich veg' },
    earlyLuteal: { title: 'Complex carbs + protein', sub: 'Quinoa, chicken, sweet potato, beans' },
    lateLuteal: { title: 'Comfort foods that nourish', sub: 'Soups, magnesium-rich foods, dark chocolate' },
  }
  return map[phase]
}
