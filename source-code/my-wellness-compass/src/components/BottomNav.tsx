import { useLocation, useNavigate } from 'react-router-dom'

const TABS = [
  { path: '/',         icon: '🏠', label: 'Today' },
  { path: '/day',      icon: '📅', label: 'Day' },
  { path: '/inbox',    icon: '📥', label: 'Inbox' },
  { path: '/insights', icon: '📊', label: 'Insights' },
  { path: '/coach',    icon: '💬', label: 'Coach' },
  { path: '/settings', icon: '⚙️', label: 'Settings' },
]

export function BottomNav() {
  const location = useLocation()
  const navigate = useNavigate()

  return (
    <nav className="bottom-nav">
      {TABS.map(tab => (
        <button
          key={tab.path}
          className={`nav-btn${location.pathname === tab.path ? ' active' : ''}`}
          onClick={() => navigate(tab.path)}
        >
          <span className="icon">{tab.icon}</span>
          <span className="label">{tab.label}</span>
        </button>
      ))}
    </nav>
  )
}
