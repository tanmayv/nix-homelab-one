export function useUltrahuman() {
  return {
    recovery: { score: 87, hrv: 58, restingHR: 52, skinTempDelta: 0.6, spo2: 98 },
    sleep: {
      score: 82,
      totalMinutes: 445,
      wakeTime: '07:15',
      bedTime: '22:00',
      deepMinutes: 95,
      remMinutes: 82,
      lightMinutes: 210,
      awakeMinutes: 12,
    },
    movement: { score: 74, steps: 4200, activeMinutes: 28 },
    isLoading: false,
  }
}
