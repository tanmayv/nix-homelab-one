import { Link, useLocation } from "react-router-dom";
import { LayoutDashboard, Settings, ListTodo, Activity, Sparkles } from "lucide-react";
import { cn } from "@/lib/utils";

const navItems = [
  { to: "/", icon: LayoutDashboard, label: "Home" },
  { to: "/todo", icon: ListTodo, label: "To-do" },
  { to: "/rhythm", icon: Activity, label: "Rhythm" },
  { to: "/coach", icon: Sparkles, label: "Coach" },
  { to: "/settings", icon: Settings, label: "Settings" },
];

export function BottomNav() {
  const { pathname } = useLocation();

  return (
    <nav className="fixed bottom-5 left-1/2 z-50 -translate-x-1/2">
      <div className="flex items-center gap-0.5 rounded-2xl border border-white/10 bg-white/[0.07] px-1.5 py-1.5 shadow-2xl backdrop-blur-2xl">
        {navItems.map(({ to, icon: Icon, label }) => {
          const active = pathname === to;
          return (
            <Link
              key={to}
              to={to}
              className={cn(
                "flex flex-col items-center gap-0.5 rounded-xl px-3.5 py-1.5 text-[10px] transition-all duration-200",
                active
                  ? "bg-primary/20 text-primary shadow-glow"
                  : "text-white/40 hover:bg-white/5 hover:text-white/70"
              )}
            >
              <Icon className="h-[19px] w-[19px]" strokeWidth={active ? 2.25 : 1.75} />
              <span className={cn("tracking-tight", active && "font-semibold")}>{label}</span>
            </Link>
          );
        })}
      </div>
    </nav>
  );
}
