import {
  addDays,
  dueDuringLeave,
  mondayOf,
  personLoad,
  singlePersonProjects,
} from "../../../shared/utils/capacity";
import { todayInBudapest } from "../../../shared/utils/okr";
import { capacityContext } from "../../utils/capacity";

const WEEKS = 6;

export default defineEventHandler(async (event) => {
  const { admin, actor } = await capacityContext(event);
  const today = todayInBudapest();
  const from = mondayOf(today);
  const to = addDays(from, WEEKS * 7 - 1);

  const results = await Promise.all([
    admin
      .from("profiles")
      .select("id,full_name,position,department_id,role")
      .eq("is_active", true)
      .order("full_name"),
    admin.from("departments").select("id,name").order("name"),
    admin.from("work_schedules").select("profile_id,weekly_hours,work_days"),
    admin.from("skills").select("id,name").order("name"),
    admin.from("profile_skills").select("profile_id,skill_id,level"),
    admin
      .from("allocations")
      .select("id,profile_id,project_id,percent,starts_on,ends_on")
      .gte("ends_on", from)
      .order("starts_on"),
    admin.from("official_holidays").select("holiday_date"),
    // Dates only: the reason and type of leave are not needed here.
    admin
      .from("leave_requests")
      .select("employee_id,start_date,end_date")
      .eq("status", "approved")
      .gte("end_date", from),
    admin
      .from("work_items")
      .select(
        "id,number,title,project_id,assignee_id,status,remaining_hours,estimated_hours,planned_start,due_date",
      )
      .not("status", "in", "(done,cancelled)")
      .limit(2000),
    admin.from("projects").select("id,name,is_active").order("name"),
    admin.from("project_assignments").select("project_id,user_id"),
    admin.from("project_skill_needs").select("project_id,skill_id,min_level"),
    // Confidential: not even read for anyone but the Director.
    actor.role === "owner"
      ? admin.from("employee_costs").select("profile_id,monthly_cost,currency")
      : Promise.resolve({ data: [], error: null }),
  ]);
  if (results.some((r) => r.error))
    throw createError({
      statusCode: 503,
      message: "Kapaciteti nuk u ngarkua.",
    });
  const [
    staff,
    departments,
    schedules,
    skills,
    profileSkills,
    allocations,
    holidays,
    leaves,
    tasks,
    projects,
    assignments,
    skillNeeds,
    costs,
  ] = results.map((r) => r.data) as [any[], ...any[][]];

  const activeProjects = new Set(
    projects!.filter((p) => p.is_active).map((p) => p.id),
  );
  const openTasks = tasks!.filter((t) => activeProjects.has(t.project_id));
  const holidayDates = holidays!.map((h) => h.holiday_date as string);
  const conflicts: { profileId: string; number: number; title: string }[] = [];

  const people = staff.map((person) => {
    const schedule = schedules!.find((s) => s.profile_id === person.id);
    const own = openTasks.filter((t) => t.assignee_id === person.id);
    const away = leaves!
      .filter((l) => l.employee_id === person.id)
      .map((l) => ({ start: l.start_date, end: l.end_date }));
    for (const t of dueDuringLeave(own, away))
      conflicts.push({
        profileId: person.id,
        number: t.number,
        title: t.title,
      });
    const allocated = allocations!.filter((a) => a.profile_id === person.id);
    const load = personLoad({
      today,
      weeks: WEEKS,
      schedule: schedule
        ? {
            weekly_hours: Number(schedule.weekly_hours),
            work_days: schedule.work_days,
          }
        : null,
      holidays: holidayDates,
      leaves: away,
      allocations: allocated,
      tasks: own.map((t) => ({
        ...t,
        remaining_hours:
          t.remaining_hours === null ? null : Number(t.remaining_hours),
        estimated_hours:
          t.estimated_hours === null ? null : Number(t.estimated_hours),
      })),
    });
    return {
      id: person.id as string,
      name: (person.full_name || "Pa emër") as string,
      position: person.position as string | null,
      departmentId: person.department_id as string | null,
      schedule: schedule
        ? {
            weeklyHours: Number(schedule.weekly_hours),
            workDays: schedule.work_days as number[],
          }
        : null,
      skills: profileSkills!
        .filter((s) => s.profile_id === person.id)
        .map((s) => ({
          name: skills!.find((k) => k.id === s.skill_id)?.name as string,
          level: s.level as number,
        })),
      allocations: allocated,
      projectIds: assignments!
        .filter((a) => a.user_id === person.id)
        .map((a) => a.project_id as string),
      openTasks: own.length,
      // Director and HR are implicit members of every project.
      anyProject: person.role !== "user",
      ...load,
    };
  });

  return {
    canAllocate: actor.role === "owner",
    today,
    to,
    people,
    departments,
    skills,
    projects: projects!.filter((p) => p.is_active),
    skillNeeds: skillNeeds!
      .filter((n) => activeProjects.has(n.project_id))
      .map((n) => ({
        project_id: n.project_id as string,
        min_level: n.min_level as number,
        skill: skills!.find((k) => k.id === n.skill_id)?.name as string,
      })),
    costs: costs!.map((c) => ({
      profile_id: c.profile_id as string,
      monthly_cost: Number(c.monthly_cost),
      currency: c.currency as string,
    })),
    risks: {
      unassigned: openTasks
        .filter((t) => !t.assignee_id)
        .map((t) => ({
          id: t.id,
          number: t.number,
          title: t.title,
          projectId: t.project_id,
        })),
      leaveConflicts: conflicts,
      singlePerson: singlePersonProjects(openTasks),
    },
  };
});
