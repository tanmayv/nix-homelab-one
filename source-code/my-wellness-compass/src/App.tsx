import { Routes, Route } from 'react-router-dom'
import { BottomNav } from './components/BottomNav'
import { Today } from './pages/Today'
import { Day } from './pages/Day'
import { Inbox } from './pages/Inbox'
import { Coach } from './pages/Coach'
import { Insights } from './pages/Insights'
import { Settings } from './pages/Settings'

export default function App() {
  return (
    <>
      <Routes>
        <Route path="/" element={<Today />} />
        <Route path="/day" element={<Day />} />
        <Route path="/inbox" element={<Inbox />} />
        <Route path="/insights" element={<Insights />} />
        <Route path="/coach" element={<Coach />} />
        <Route path="/settings" element={<Settings />} />
      </Routes>
      <BottomNav />
    </>
  )
}
