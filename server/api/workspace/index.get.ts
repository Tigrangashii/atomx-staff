import { serverSupabaseClient } from "#supabase/server";
import { addDays, mondayOf, personLoad } from "../../../shared/utils/capacity";
import {
  keyResultProgress,
  latestVerified,
  todayInBudapest,
} from "../../../shared/utils/okr";
import { strategyContext } from "../../utils/strategy";

const TASK =
  "id,number,title,project_id,priority,status,planned_start,due_date,blocked_reason,assignee_id,reviewer_id,blocker_owner_id,remaining_hours,estimated_hours";

/**
 * Everything one person needs for the day. Rows are read with their own
 * session, so RLS limits them; the service client only reads the caller's own
 * activity log.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const client = await serverSupabaseClient(event);
  const today = todayInBudapest();
  const monday = mondayOf(today);
  const fail = () =>
    createError({ statusCode: 503, message: "Hapësira nuk u ngarkua." });

  const results = await Promise.all([
    client
      .from("work_items")
      .select(TASK)
      .or(
        `assignee_id.eq.${actor.id},reviewer_id.eq.${actor.id},blocker_owner_id.eq.${actor.id}`,
      )
      .not("status", "in", "(done,cancelled)")
      .limit(500),
    admin
      .from("business_events")
      .select("entity_id,created_at")
      .eq("actor_id", actor.id)
      .eq("entity_type", "work_item")
      .gte("created_at", `${addDays(today, -1)}T00:00:00Z`)
      .limit(500),
    client.from("projects").select("id,name").eq("is_active", true),
    client
      .from("project_assignments")
      .select("project_id")
      .eq("user_id", actor.id),
    client
      .from("milestones")
      .select("id,project_id,title,planned_date,status")
      .not("status", "in", "(completed,cancelled)")
      .lte("planned_date", addDays(today, 30))
      .order("planned_date")
      .limit(8),
    client
      .from("key_results")
      .select(
        "id,title,direction,baseline,target,objectives!inner(title,status)",
      )
      .eq("owner_id", actor.id)
      .eq("status", "active")
      .eq("objectives.status", "active")
      .limit(20),
    client
      .from("work_schedules")
      .select("weekly_hours,work_days")
      .eq("profile_id", actor.id)
      .maybeSingle(),
    client.from("official_holidays").select("holiday_date"),
    client
      .from("leave_requests")
      .select("start_date,end_date")
      .eq("employee_id", actor.id)
      .eq("status", "approved")
      .gte("end_date", monday),
    client
      .from("attendance")
      .select("check_in,check_out")
      .eq("employee_id", actor.id)
      .eq("work_date", today)
      .maybeSingle(),
    client
      .from("notifications")
      .select("id,title,message,created_at")
      .eq("user_id", actor.id)
      .eq("is_read", false)
      .order("created_at", { ascending: false })
      .limit(5),
  ]);
  if (results.some((r) => r.error)) throw fail();
  const [
    tasks,
    events,
    projects,
    assignments,
    milestones,
    keyResults,
    schedule,
    holidays,
    leaves,
    attendance,
    notifications,
  ] = results.map((r) => r.data) as any[];

  const touchedIds = [
    ...new Set<string>(
      events
        .filter((e: any) => todayInBudapest(new Date(e.created_at)) === today)
        .map((e: any) => e.entity_id),
    ),
  ];
  const touched = touchedIds.length
    ? await client.from("work_items").select(TASK).in("id", touchedIds)
    : { data: [], error: null };
  if (touched.error) throw fail();

  const krIds = keyResults.map((k: any) => k.id);
  const measurements = krIds.length
    ? await client
        .from("key_result_measurements")
        .select("*")
        .in("key_result_id", krIds)
    : { data: [], error: null };
  if (measurements.error) throw fail();

  const mine = tasks.filter((t: any) => t.assignee_id === actor.id);
  const week = personLoad({
    today,
    weeks: 1,
    schedule: schedule
      ? {
          weekly_hours: Number(schedule.weekly_hours),
          work_days: schedule.work_days,
        }
      : null,
    holidays: holidays.map((h: any) => h.holiday_date),
    leaves: leaves.map((l: any) => ({ start: l.start_date, end: l.end_date })),
    allocations: [],
    tasks: mine.map((t: any) => ({
      ...t,
      remaining_hours:
        t.remaining_hours === null ? null : Number(t.remaining_hours),
      estimated_hours:
        t.estimated_hours === null ? null : Number(t.estimated_hours),
    })),
  });
  const myProjects = new Set(assignments.map((a: any) => a.project_id));

  return {
    actorId: actor.id,
    today,
    tasks,
    touched: touched.data,
    projects,
    myProjects: projects.filter((p: any) => myProjects.has(p.id)),
    milestones,
    goals: keyResults.map((k: any) => {
      const latest = latestVerified(
        (measurements.data as any[]).filter((m) => m.key_result_id === k.id),
      );
      return {
        id: k.id as string,
        title: k.title as string,
        objective: k.objectives.title as string,
        progress: keyResultProgress(k, latest ? Number(latest.value) : null),
      };
    }),
    week: {
      ...week.weeks[0]!,
      unestimated: week.unestimated,
      undated: week.undated,
    },
    attendance,
    notifications,
  };
});
