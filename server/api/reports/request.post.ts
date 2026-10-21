import { hrActor, hrDbError, scheduleHrEmails } from "../../utils/hr";
export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const d = await readBody(event);
  if (
    !d ||
    !/^\d{4}-\d{2}-\d{2}$/.test(d.report_date || "") ||
    !["completed", "in_progress", "waiting", "blocked"].includes(
      d.project_status,
    ) ||
    [d.project_name, d.content, d.completed_tasks, d.tomorrow_plan].some(
      (v) => typeof v !== "string" || !v.trim(),
    ) ||
    !Number.isFinite(Number(d.hours_worked)) ||
    d.hours_worked === null ||
    Number(d.hours_worked) < 0 ||
    Number(d.hours_worked) > 24
  )
    throw createError({
      statusCode: 400,
      message: "Plotëso fushat e detyrueshme dhe orët 0–24.",
    });
  const { data, error } = await admin
    .from("daily_reports")
    .insert({
      employee_id: actor.id,
      report_date: d.report_date,
      project_name: d.project_name.trim(),
      content: d.content.trim(),
      completed_tasks: d.completed_tasks.trim(),
      tomorrow_plan: d.tomorrow_plan.trim(),
      problems: typeof d.problems === "string" ? d.problems.trim() : null,
      hours_worked: Number(d.hours_worked),
      project_status: d.project_status,
    })
    .select("id")
    .single();
  if (error) hrDbError(error);
  await scheduleHrEmails(event, { kind: "report", sourceId: data!.id });
  return data;
});
