import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Switch } from "@/components/ui/switch";
import { Bell } from "lucide-react";
import { REMINDER_CARDS, toggleReminderCard } from "@/lib/reminderCards";
import { useHiddenReminderCards } from "@/hooks/useHiddenReminderCards";

/**
 * Settings panel: toggle which reminder cards appear on the home screen
 * (and which optional reminders surface in the to-do list).
 */
export function RemindersSettings() {
  const hidden = useHiddenReminderCards();

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="text-base flex items-center gap-2">
          <Bell className="h-4 w-4" /> Reminder cards
        </CardTitle>
        <p className="text-xs text-muted-foreground mt-1">
          Choose which cards appear on your home screen. Turn off the ones you don't need today —
          you can always switch them back on.
        </p>
      </CardHeader>
      <CardContent className="space-y-3">
        {REMINDER_CARDS.map((card) => {
          const visible = !hidden.has(card.id);
          return (
            <div key={card.id} className="flex items-start justify-between gap-3">
              <div className="flex-1 min-w-0">
                <p className="text-sm font-medium leading-tight">{card.label}</p>
                <p className="text-xs text-muted-foreground mt-0.5 leading-snug">{card.description}</p>
              </div>
              <Switch
                checked={visible}
                onCheckedChange={(next) => toggleReminderCard(card.id, next)}
                aria-label={`Toggle ${card.label}`}
              />
            </div>
          );
        })}
      </CardContent>
    </Card>
  );
}