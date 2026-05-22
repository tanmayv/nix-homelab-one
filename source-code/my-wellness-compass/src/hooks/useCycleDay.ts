import { useEffect, useState } from 'react'
import { supabase, DEMO_USER_ID } from '../lib/supabase'

export function useCycleDay() {
  const [day, setDay] = useState(9)

  useEffect(() => {
    if (!supabase) return
    supabase
      .from('cycle_entries')
      .select('start_date')
      .eq('user_id', DEMO_USER_ID)
      .order('start_date', { ascending: false })
      .limit(1)
      .then(({ data }) => {
        if (data?.[0]) {
          const diff = Math.floor(
            (Date.now() - new Date(data[0].start_date).getTime()) / 86400000,
          ) + 1
          setDay(Math.min(Math.max(diff, 1), 35))
        }
      })
  }, [])

  return day
}
