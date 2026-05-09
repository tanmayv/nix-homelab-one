import { useEffect, useMemo, useRef, useState } from "react";
import { format, subDays, addDays, isToday as isDateToday, isTomorrow as isDateTomorrow } from "date-fns";
import { useSearchParams } from "react-router-dom";
import {
  DndContext,
  closestCenter,
  KeyboardSensor,
  PointerSensor,
  TouchSensor,
  useSensor,
  useSensors,
  type DragEndEvent,
} from "@dnd-kit/core";
import {
  arrayMove,
  SortableContext,
  sortableKeyboardCoordinates,
  useSortable,
  verticalListSortingStrategy,
} from "@dnd-kit/sortable";
import { CSS } from "@dnd-kit/utilities";
import { motion, useMotionValue, useTransform, type PanInfo } from "framer-motion";
import { CheckCircle2, Circle, GripVertical, Plus, Sparkles, Pill, Sun, Briefcase, Trash2, Cloud, CloudRain, Home, CalendarPlus, Pencil, Check, X, ChevronDown } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { cn } from "@/lib/utils";
import type { Weather } from "@/hooks/useWeather";
import { buildSuggestedTasks, CATEGORY_META, CATEGORY_ORDER, type CheckIn, type SuggestedTask, type TaskCategory } from "@/lib/todoSuggestions";
import { buildRhythmTasks } from "@/lib/rhythmTasks";
import { cycleDayToWeek } from "@/lib/cycleWeek";
import { applyOverrides, setOverride } from "@/lib/customizations";
import * as api from "@/lib/apiClient";
import { useCustomizations } from "@/hooks/useCustomizations";
import { useReflectionReminders } from "@/hooks/useReflectionReminders";
import { useHiddenReminderCards } from "@/hooks/useHiddenReminderCards";
import { TodoDateStrip } from "@/components/TodoDateStrip";

// Tracker-like suggestion ids that have a dedicated card on the home screen.
// These are demoted to a muted "Also on home" section so the active list stays motivating.
const HOME_TRACKER_IDS = new Set<string>(["eye-break", "rest-pause"]);

// Priority order for the focused top-of-list. Lower number = higher priority.
function priorityFor(item: TodoItem): number {
  // Reflection-driven reminders: ids start with "reflect-"
  if (item.id.startsWith("rhythm-")) return 0;
  if (item.id.startsWith("reflect-")) return 1;
  if (item.category === "office" || item.id === "out-prep") return 2;
  if (item.category === "workout") return 3;
  if (item.id.startsWith("prep-")) return 4;
  if (item.custom) return 5;
  return 6;
}

const FOCUS_CAP = 5;

interface Props {
  waterGlasses: number;
  waterGoal: number;
  bedtime?: string;
  weather?: Weather | null;
  isOfficeDay?: boolean;
  checkIn?: CheckIn;
  lastSalonVisit?: string | null;
  salonIntervalDays?: number;
  cycleDay?: number | null;
  mindfulnessMinutes?: number;
  untakenSupplementsCount?: number;
}

interface TodoItem {
  id: string;
  label: string;
  detail?: string;
  done: boolean;
  custom: boolean;
  category: TaskCategory;
  isSupplement?: boolean;
  contextIcon?: "weather" | "office";
  createdAt: number; // ms
}

interface CustomTask {
  id: string;
  label: string;
  category: TaskCategory;
  createdAt: number;
}

interface DeferredSuggestion {
  id: string;
  label: string;
  category: TaskCategory;
}

interface DayState {
  order: string[]; // task ids in order
  done: Record<string, boolean>;
  customs: CustomTask[];
  removedSuggestions: string[]; // suggestion ids the user dismissed
  deferredSuggestions?: DeferredSuggestion[]; // suggestions deferred from a previous day → become customs today
}

const STORAGE_PREFIX = "todos:";

function emptyDayState(): DayState {
  return { order: [], done: {}, customs: [], removedSuggestions: [], deferredSuggestions: [] };
}

function loadDayState(date: string): DayState {
  try {
    const raw = localStorage.getItem(`${STORAGE_PREFIX}${date}`);
    if (raw) {
      const parsed = JSON.parse(raw);
      // Backward-compat: ensure customs have category
      const customs: CustomTask[] = (parsed.customs ?? []).map((c: any) => ({
        id: c.id,
        label: c.label,
        category: c.category ?? "personal",
        createdAt: c.createdAt ?? Date.now(),
      }));
      return { ...emptyDayState(), ...parsed, customs };
    }
  } catch {}
  return emptyDayState();
}

function saveDayState(date: string, state: DayState) {
  try {
    localStorage.setItem(`${STORAGE_PREFIX}${date}`, JSON.stringify(state));
  } catch {}
  window.dispatchEvent(new CustomEvent("todos:changed"));
  void api.upsertTodoState(date, state).catch(() => {});
}

async function hydrateDayStateFromSupabase(date: string): Promise<DayState | null> {
  try {
    const row = await api.getTodoState(date);
    if (!row) return null;
    const parsed = row.day_state as DayState;
    const customs: CustomTask[] = (parsed.customs ?? []).map((c: any) => ({
      id: c.id,
      label: c.label,
      category: c.category ?? "personal",
      createdAt: c.createdAt ?? Date.now(),
    }));
    const hydrated: DayState = { ...emptyDayState(), ...parsed, customs };
    try { localStorage.setItem(`${STORAGE_PREFIX}${date}`, JSON.stringify(hydrated)); } catch {}
    return hydrated;
  } catch {
    return null;
  }
}

export function TodoList({ waterGlasses, waterGoal, bedtime, weather, isOfficeDay, checkIn, lastSalonVisit, salonIntervalDays, cycleDay, mindfulnessMinutes, untakenSupplementsCount }: Props) {
  const todayDate = new Date();
  const today = format(todayDate, "yyyy-MM-dd");
  const yesterday = format(subDays(todayDate, 1), "yyyy-MM-dd");

  const [searchParams, setSearchParams] = useSearchParams();
  // ?date=tomorrow or ?date=YYYY-MM-DD lets other surfaces deep-link into a
  // specific day (used by the home "Plan tomorrow" nudge).
  const initialDate = (() => {
    const param = searchParams.get("date");
    if (!param) return todayDate;
    if (param === "tomorrow") return addDays(todayDate, 1);
    if (param === "today") return todayDate;
    if (param === "yesterday") return subDays(todayDate, 1);
    const parsed = new Date(param);
    return isNaN(parsed.getTime()) ? todayDate : parsed;
  })();
  const [selectedDate, setSelectedDate] = useState<Date>(initialDate);

  // Clear the query param after we honour it so navigating back doesn't keep
  // forcing a date and the user's later swipes win.
  useEffect(() => {
    if (searchParams.get("date")) {
      const next = new URLSearchParams(searchParams);
      next.delete("date");
      setSearchParams(next, { replace: true });
    }
    // run once on mount
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const activeDateStr = format(selectedDate, "yyyy-MM-dd");
  const nextDateStr = format(addDays(selectedDate, 1), "yyyy-MM-dd");
  const isViewingToday = activeDateStr === today;
  const isViewingPast = activeDateStr < today;

  const [state, setState] = useState<DayState>(() => emptyDayState());
  const [newTask, setNewTask] = useState("");
  const [newCategory, setNewCategory] = useState<TaskCategory>("personal");
  const carriedOver = useRef(false);

  // Initial load for today only: carry over incomplete custom tasks from yesterday
  // and materialize any deferred suggestions into today's customs.
  useEffect(() => {
    // Hydrate selected date from Supabase (restores data if localStorage was cleared)
    hydrateDayStateFromSupabase(activeDateStr).then((remote) => {
      if (remote) setState(remote);
    });
    if (activeDateStr !== today) {
      hydrateDayStateFromSupabase(yesterday);
    }

    const todayState = loadDayState(today);
    if (!carriedOver.current) {
      carriedOver.current = true;
      const ystState = loadDayState(yesterday);
      const incompleteCustoms = ystState.customs.filter((c) => !ystState.done[c.id]);
      if (incompleteCustoms.length > 0) {
        const existingIds = new Set(todayState.customs.map((c) => c.id));
        const toAdd = incompleteCustoms.filter((c) => !existingIds.has(c.id));
        if (toAdd.length > 0) {
          todayState.customs = [...toAdd, ...todayState.customs];
          todayState.order = [...toAdd.map((c) => c.id), ...todayState.order];
        }
      }
      const deferred = todayState.deferredSuggestions ?? [];
      if (deferred.length > 0) {
        const existingIds = new Set(todayState.customs.map((c) => c.id));
        const newCustoms: CustomTask[] = deferred
          .filter((d) => !existingIds.has(d.id))
          .map((d) => ({ id: d.id, label: d.label, category: d.category, createdAt: Date.now() }));
        if (newCustoms.length > 0) {
          todayState.customs = [...newCustoms, ...todayState.customs];
          todayState.order = [...newCustoms.map((c) => c.id), ...todayState.order];
        }
        todayState.deferredSuggestions = [];
      }
      saveDayState(today, todayState);
    }
    // Load state for whichever date is currently selected
    setState(loadDayState(activeDateStr));
  }, [today, yesterday, activeDateStr]);

  const todoOverrides = useCustomizations("todo");
  const reflectionReminders = useReflectionReminders();
  const hiddenCards = useHiddenReminderCards();
  const suggestions = useMemo<SuggestedTask[]>(() => {
    // Suggestions are time-of-day aware and only meaningful for today.
    if (!isViewingToday) return [];
    const base = buildSuggestedTasks({ waterGlasses, waterGoal, bedtime, weather, isOfficeDay, checkIn, lastSalonVisit, salonIntervalDays, mindfulnessMinutes, untakenSupplementsCount });
    const hour = new Date().getHours() + new Date().getMinutes() / 60;
    const cycleWeek = cycleDay ? cycleDayToWeek(cycleDay) : null;
    const rhythm = buildRhythmTasks(cycleWeek, hour);
    const all = applyOverrides([...reflectionReminders, ...rhythm, ...base], todoOverrides);
    // Honour reminder-card visibility: hidden cards drop their matching todo
    // suggestions too, so turning off "Salon visit reminder" actually quiets it.
    return all.filter((s) => {
      if (s.id === "salon" && hiddenCards.has("salon")) return false;
      return true;
    });
  }, [isViewingToday, waterGlasses, waterGoal, bedtime, weather, isOfficeDay, checkIn, lastSalonVisit, salonIntervalDays, cycleDay, todoOverrides, reflectionReminders, mindfulnessMinutes, untakenSupplementsCount, hiddenCards]);

  // Build full ordered list
  const items = useMemo<TodoItem[]>(() => {
    const visibleSuggestions = suggestions.filter((s) => !state.removedSuggestions.includes(s.id));
    const suggestionItems: TodoItem[] = visibleSuggestions.map((s) => ({
      id: s.id,
      label: s.label,
      detail: s.detail,
      done: !!state.done[s.id],
      custom: false,
      category: s.category,
      isSupplement: s.isSupplement,
      contextIcon: s.contextIcon,
      createdAt: 0,
    }));
    const customItems: TodoItem[] = state.customs.map((c) => ({
      id: c.id,
      label: c.label,
      done: !!state.done[c.id],
      custom: true,
      category: c.category,
      createdAt: c.createdAt,
    }));
    const all = [...suggestionItems, ...customItems];
    const byId = new Map(all.map((i) => [i.id, i]));
    const ordered: TodoItem[] = [];
    const seen = new Set<string>();
    for (const id of state.order) {
      const it = byId.get(id);
      if (it) {
        ordered.push(it);
        seen.add(id);
      }
    }
    for (const it of all) {
      if (!seen.has(it.id)) ordered.push(it);
    }
    return ordered;
  }, [suggestions, state]);

  // Split out home-screen-style trackers (rendered in a muted footer).
  const trackerItems = useMemo(
    () => items.filter((i) => HOME_TRACKER_IDS.has(i.id)),
    [items],
  );
  const actionableItems = useMemo(
    () => items.filter((i) => !HOME_TRACKER_IDS.has(i.id)),
    [items],
  );

  // Sort actionable items: incomplete first (by priority), then completed.
  const sortedActionable = useMemo(() => {
    const orderIndex = (id: string) => {
      const i = state.order.indexOf(id);
      return i === -1 ? Number.MAX_SAFE_INTEGER : i;
    };
    return [...actionableItems].sort((a, b) => {
      if (a.done !== b.done) return a.done ? 1 : -1;
      const pa = priorityFor(a);
      const pb = priorityFor(b);
      if (pa !== pb) return pa - pb;
      return orderIndex(a.id) - orderIndex(b.id);
    });
  }, [actionableItems, state.order]);

  const focusItems = sortedActionable.slice(0, FOCUS_CAP);
  const moreItems = sortedActionable.slice(FOCUS_CAP);

  // When expanded, group "more" items by category. When collapsed (≤5), no headers.
  const moreGrouped = useMemo(() => {
    const map = new Map<TaskCategory, TodoItem[]>();
    for (const it of moreItems) {
      if (!map.has(it.category)) map.set(it.category, []);
      map.get(it.category)!.push(it);
    }
    return CATEGORY_ORDER.filter((c) => map.has(c)).map((c) => ({ category: c, items: map.get(c)! }));
  }, [moreItems]);

  const [showMore, setShowMore] = useState(false);
  const [showTrackers, setShowTrackers] = useState(false);

  const update = (next: DayState) => {
    setState(next);
    saveDayState(activeDateStr, next);
  };

  const toggleDone = (id: string) => {
    update({ ...state, done: { ...state.done, [id]: !state.done[id] } });
  };

  const removeItem = (item: TodoItem) => {
    const nextDone = { ...state.done };
    delete nextDone[item.id];
    const nextOrder = state.order.filter((i) => i !== item.id);
    if (item.custom) {
      update({
        ...state,
        order: nextOrder,
        done: nextDone,
        customs: state.customs.filter((c) => c.id !== item.id),
      });
    } else {
      update({
        ...state,
        order: nextOrder,
        done: nextDone,
        removedSuggestions: [...state.removedSuggestions, item.id],
      });
    }
  };

  const deferToTomorrow = (item: TodoItem) => {
    if (item.done) return;
    // Write into the next day's stored state so it shows up there
    const tState = loadDayState(nextDateStr);
    const deferred = tState.deferredSuggestions ?? [];
    const existsDeferred = deferred.some((d) => d.id === item.id);
    const existsCustom = tState.customs.some((c) => c.id === item.id);
    if (!existsDeferred && !existsCustom) {
      tState.deferredSuggestions = [
        ...deferred,
        { id: item.id, label: item.label, category: item.category },
      ];
      saveDayState(nextDateStr, tState);
    }
    // Remove from the currently viewed day
    const nextDone = { ...state.done };
    delete nextDone[item.id];
    const nextOrder = state.order.filter((i) => i !== item.id);
    if (item.custom) {
      update({
        ...state,
        order: nextOrder,
        done: nextDone,
        customs: state.customs.filter((c) => c.id !== item.id),
      });
    } else {
      update({
        ...state,
        order: nextOrder,
        done: nextDone,
        removedSuggestions: [...state.removedSuggestions, item.id],
      });
    }
  };

  const editItem = (item: TodoItem, nextLabel: string) => {
    const label = nextLabel.trim();
    if (!label || label === item.label) return;
    if (item.custom) {
      update({
        ...state,
        customs: state.customs.map((c) => (c.id === item.id ? { ...c, label } : c)),
      });
    } else {
      // Persist as a customization override so the suggestion shows the new label everywhere.
      setOverride("todo", item.id, { label });
    }
  };

  const editCategory = (item: TodoItem, nextCategory: TaskCategory) => {
    if (!item.custom || nextCategory === item.category) return;
    update({
      ...state,
      customs: state.customs.map((c) =>
        c.id === item.id ? { ...c, category: nextCategory } : c,
      ),
    });
  };

  const addCustom = () => {
    const label = newTask.trim();
    if (!label) return;
    const id = `c-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
    const custom: CustomTask = { id, label, category: newCategory, createdAt: Date.now() };
    update({
      ...state,
      customs: [...state.customs, custom],
      order: [...state.order, id],
    });
    setNewTask("");
  };

  const sensors = useSensors(
    useSensor(PointerSensor, { activationConstraint: { delay: 200, tolerance: 6 } }),
    useSensor(TouchSensor, { activationConstraint: { delay: 200, tolerance: 6 } }),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  );

  const handleDragEnd = (event: DragEndEvent) => {
    const { active, over } = event;
    if (!over || active.id === over.id) return;
    const ids = items.map((i) => i.id);
    const oldIndex = ids.indexOf(String(active.id));
    const newIndex = ids.indexOf(String(over.id));
    if (oldIndex < 0 || newIndex < 0) return;
    const nextOrder = arrayMove(ids, oldIndex, newIndex);
    update({ ...state, order: nextOrder });
  };

  const totalDone = items.filter((i) => i.done).length;

  const titleLabel = isDateToday(selectedDate)
    ? "Today's to-do"
    : isDateTomorrow(selectedDate)
      ? "Tomorrow's to-do"
      : `${format(selectedDate, "EEE, MMM d")}`;

  return (
    <Card className="bg-sky-light">
      <CardContent className="p-4">
        <div className="mb-3">
          <TodoDateStrip selectedDate={selectedDate} onSelect={setSelectedDate} />
        </div>

        <div className="flex items-center justify-between mb-3">
          <div className="flex items-center gap-2">
            <Sparkles className="h-5 w-5 text-sky" />
            <span className="font-semibold text-sm">{titleLabel}</span>
            <span className="text-xs text-muted-foreground">· {totalDone}/{items.length}</span>
          </div>
          <div className="flex items-center gap-2 text-xs text-muted-foreground">
            {isViewingToday && weather && (
              <span className="flex items-center gap-1">
                {weather.isRainy ? <CloudRain className="h-3.5 w-3.5" /> : weather.isHot || weather.isPleasant ? <Sun className="h-3.5 w-3.5" /> : <Cloud className="h-3.5 w-3.5" />}
                {Math.round(weather.tempC)}°
              </span>
            )}
            {isViewingToday && isOfficeDay !== undefined && (
              <span className="flex items-center gap-1">
                {isOfficeDay ? <Briefcase className="h-3.5 w-3.5" /> : <Home className="h-3.5 w-3.5" />}
              </span>
            )}
          </div>
        </div>

        {items.length === 0 ? (
          <p className="text-xs text-muted-foreground py-6 text-center">
            {isViewingPast
              ? "No tasks recorded for this day."
              : "Nothing planned yet — add a task below."}
          </p>
        ) : (
          <p className="text-[11px] text-muted-foreground mb-3">
            Tap ✎ to edit · Long-press to reorder · Swipe left to delete · Swipe right to move forward
          </p>
        )}

        <DndContext sensors={sensors} collisionDetection={closestCenter} onDragEnd={handleDragEnd}>
          <SortableContext items={items.map((i) => i.id)} strategy={verticalListSortingStrategy}>
            <div className="flex flex-col gap-4">
              {/* Focus list — clean, numbered, no headers */}
              {focusItems.length > 0 && (
                <div className="flex flex-col gap-2">
                  {focusItems.map((item, idx) => (
                    <div key={item.id} className="flex items-start gap-2">
                      <span className="text-xs font-semibold text-muted-foreground/70 mt-3 w-4 text-right shrink-0">
                        {idx + 1}.
                      </span>
                      <div className="flex-1 min-w-0">
                        <SortableTodoRow
                          item={item}
                          onToggle={() => toggleDone(item.id)}
                          onDelete={() => removeItem(item)}
                          onDefer={() => deferToTomorrow(item)}
                          onEdit={(label) => editItem(item, label)}
                          onEditCategory={(cat) => editCategory(item, cat)}
                        />
                      </div>
                    </div>
                  ))}
                </div>
              )}

              {/* Show more — grouped by category */}
              {moreItems.length > 0 && (
                <div>
                  <button
                    type="button"
                    onClick={() => setShowMore((v) => !v)}
                    className="flex items-center gap-1.5 text-xs font-medium text-muted-foreground hover:text-foreground py-1 px-1"
                  >
                    <ChevronDown className={cn("h-3.5 w-3.5 transition-transform", showMore && "rotate-180")} />
                    {showMore ? "Hide" : `Show ${moreItems.length} more`}
                  </button>
                  {showMore && (
                    <div className="flex flex-col gap-3 mt-2">
                      {moreGrouped.map(({ category, items: groupItems }) => {
                        const meta = CATEGORY_META[category];
                        return (
                          <div key={category}>
                            <div className="px-1 mb-1.5">
                              <span className="text-[10px] font-semibold text-muted-foreground uppercase tracking-wide">
                                {meta.emoji} {meta.label}
                              </span>
                            </div>
                            <div className="flex flex-col gap-2">
                              {groupItems.map((item) => (
                                <SortableTodoRow
                                  key={item.id}
                                  item={item}
                                  onToggle={() => toggleDone(item.id)}
                                  onDelete={() => removeItem(item)}
                                  onDefer={() => deferToTomorrow(item)}
                                  onEdit={(label) => editItem(item, label)}
                                  onEditCategory={(cat) => editCategory(item, cat)}
                                />
                              ))}
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </div>
              )}

              {/* Also tracked on home — muted footer */}
              {trackerItems.length > 0 && (
                <div className="opacity-70">
                  <button
                    type="button"
                    onClick={() => setShowTrackers((v) => !v)}
                    className="flex items-center gap-1.5 text-[11px] font-medium text-muted-foreground hover:text-foreground py-1 px-1"
                  >
                    <ChevronDown className={cn("h-3 w-3 transition-transform", showTrackers && "rotate-180")} />
                    Also tracked on home ({trackerItems.length})
                  </button>
                  {showTrackers && (
                    <div className="flex flex-col gap-2 mt-2">
                      {trackerItems.map((item) => (
                        <SortableTodoRow
                          key={item.id}
                          item={item}
                          onToggle={() => toggleDone(item.id)}
                          onDelete={() => removeItem(item)}
                          onDefer={() => deferToTomorrow(item)}
                          onEdit={(label) => editItem(item, label)}
                          onEditCategory={(cat) => editCategory(item, cat)}
                        />
                      ))}
                    </div>
                  )}
                </div>
              )}
            </div>
          </SortableContext>
        </DndContext>

        <div className="flex gap-2 mt-4">
          <Select value={newCategory} onValueChange={(v) => setNewCategory(v as TaskCategory)}>
            <SelectTrigger className="h-9 w-[110px] bg-background/70 text-xs">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              {CATEGORY_ORDER.map((c) => (
                <SelectItem key={c} value={c} className="text-xs">
                  {CATEGORY_META[c].emoji} {CATEGORY_META[c].label}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
          <Input
            value={newTask}
            onChange={(e) => setNewTask(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === "Enter") {
                e.preventDefault();
                addCustom();
              }
            }}
            placeholder="Add your own task…"
            className="h-9 bg-background/70 text-sm flex-1"
          />
          <Button size="sm" onClick={addCustom} className="h-9 px-3" disabled={!newTask.trim()}>
            <Plus className="h-4 w-4" />
          </Button>
        </div>
      </CardContent>
    </Card>
  );
}

interface RowProps {
  item: TodoItem;
  onToggle: () => void;
  onDelete: () => void;
  onDefer: () => void;
  onEdit: (label: string) => void;
  onEditCategory?: (category: TaskCategory) => void;
}

function SortableTodoRow({ item, onToggle, onDelete, onDefer, onEdit, onEditCategory }: RowProps) {
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({ id: item.id });
  const [isEditing, setIsEditing] = useState(false);
  const [draft, setDraft] = useState(item.label);
  const [draftCategory, setDraftCategory] = useState<TaskCategory>(item.category);

  useEffect(() => {
    if (!isEditing) setDraft(item.label);
  }, [item.label, isEditing]);

  useEffect(() => {
    if (!isEditing) setDraftCategory(item.category);
  }, [item.category, isEditing]);

  const commit = () => {
    onEdit(draft);
    if (item.custom && onEditCategory && draftCategory !== item.category) {
      onEditCategory(draftCategory);
    }
    setIsEditing(false);
  };
  const cancel = () => {
    setDraft(item.label);
    setDraftCategory(item.category);
    setIsEditing(false);
  };

  const style = {
    transform: CSS.Transform.toString(transform),
    transition,
    opacity: isDragging ? 0.6 : 1,
    zIndex: isDragging ? 10 : "auto",
  } as React.CSSProperties;

  const x = useMotionValue(0);
  // Show red (delete) when swiping left (x < 0), sage (defer) when swiping right (x > 0)
  const deleteOpacity = useTransform(x, [-160, -40, 0], [1, 0.3, 0]);
  const deferOpacity = useTransform(x, [0, 40, 160], [0, 0.3, 1]);

  const handleDragEnd = (_: unknown, info: PanInfo) => {
    const triggered = Math.abs(info.offset.x) > 100 || Math.abs(info.velocity.x) > 500;
    if (triggered) {
      if (info.offset.x < 0) onDelete();
      else onDefer();
    } else {
      x.set(0);
    }
  };

  return (
    <div ref={setNodeRef} style={style} className="relative">
      <motion.div
        style={{ opacity: deleteOpacity }}
        className="absolute inset-0 rounded-xl bg-destructive flex items-center justify-start px-4 pointer-events-none"
      >
        <Trash2 className="h-4 w-4 text-destructive-foreground" />
      </motion.div>
      <motion.div
        style={{ opacity: deferOpacity }}
        className="absolute inset-0 rounded-xl bg-sage flex items-center justify-end px-4 pointer-events-none"
      >
        <CalendarPlus className="h-4 w-4 text-sage-foreground" />
      </motion.div>

      <motion.div
        drag={isEditing ? false : "x"}
        dragConstraints={{ left: 0, right: 0 }}
        dragElastic={0.6}
        onDragEnd={handleDragEnd}
        style={{ x }}
        className="relative rounded-xl bg-background/80 p-3 flex items-start gap-2 touch-pan-y"
      >
        {!isEditing && (
          <button
            type="button"
            {...attributes}
            {...listeners}
            aria-label="Drag to reorder"
            className="text-muted-foreground/60 mt-0.5 cursor-grab active:cursor-grabbing touch-none"
          >
            <GripVertical className="h-4 w-4" />
          </button>
        )}

        {isEditing ? (
          <div className="flex-1 min-w-0 flex flex-col gap-2">
            <div className="flex items-center gap-1">
              <Input
                autoFocus
                value={draft}
                onChange={(e) => setDraft(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter") { e.preventDefault(); commit(); }
                  else if (e.key === "Escape") { e.preventDefault(); cancel(); }
                }}
                className="h-8 text-sm bg-background border-border"
              />
              <button
                type="button"
                onClick={commit}
                aria-label="Save"
                className="p-1.5 rounded-md text-sage hover:bg-sage/10"
              >
                <Check className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={cancel}
                aria-label="Cancel"
                className="p-1.5 rounded-md text-muted-foreground hover:bg-muted"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            {item.custom && onEditCategory && (
              <div className="flex items-center gap-2">
                <span className="text-[10px] uppercase tracking-wide text-muted-foreground font-semibold">
                  Tag
                </span>
                <Select value={draftCategory} onValueChange={(v) => setDraftCategory(v as TaskCategory)}>
                  <SelectTrigger className="h-7 w-[140px] bg-background border-border text-xs">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    {CATEGORY_ORDER.map((c) => (
                      <SelectItem key={c} value={c} className="text-xs">
                        {CATEGORY_META[c].emoji} {CATEGORY_META[c].label}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
            )}
          </div>
        ) : (
          <>
            <button
              type="button"
              onClick={onToggle}
              className="flex items-start gap-2 flex-1 min-w-0 text-left"
            >
              {item.done ? (
                <CheckCircle2 className="h-5 w-5 text-sage shrink-0 mt-0.5" />
              ) : (
                <Circle className="h-5 w-5 text-muted-foreground shrink-0 mt-0.5" />
              )}
              <div className="min-w-0 flex-1">
                <div className="flex items-center gap-1.5">
                  {item.isSupplement && <Pill className="h-3.5 w-3.5 text-peach shrink-0" />}
                  {item.contextIcon === "weather" && <Sun className="h-3.5 w-3.5 text-sky shrink-0" />}
                  {item.contextIcon === "office" && <Briefcase className="h-3.5 w-3.5 text-lavender shrink-0" />}
                  <p className={cn("text-sm font-medium leading-tight", item.done && "text-muted-foreground line-through")}>
                    {item.label}
                  </p>
                </div>
                {item.detail && <p className="text-xs text-muted-foreground mt-1">{item.detail}</p>}
              </div>
            </button>
            <button
              type="button"
              onClick={() => setIsEditing(true)}
              aria-label="Edit task"
              className="text-muted-foreground/60 hover:text-foreground p-1 mt-0.5 shrink-0"
            >
              <Pencil className="h-3.5 w-3.5" />
            </button>
          </>
        )}
      </motion.div>
    </div>
  );
}
