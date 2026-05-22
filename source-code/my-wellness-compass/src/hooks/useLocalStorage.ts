import { useState } from 'react'

type Updater<T> = (prev: T) => T

export function useLocalStorage<T>(key: string, initialValue: T) {
  const [stored, setStored] = useState<T>(() => {
    try {
      const item = localStorage.getItem(key)
      return item ? (JSON.parse(item) as T) : initialValue
    } catch {
      return initialValue
    }
  })

  const set = (value: T | Updater<T>) => {
    setStored(prev => {
      const next = typeof value === 'function' ? (value as Updater<T>)(prev) : value
      try { localStorage.setItem(key, JSON.stringify(next)) } catch {}
      return next
    })
  }

  return [stored, set] as const
}
