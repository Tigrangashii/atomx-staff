import {
  assignmentData,
  assignmentRequest,
  parseAssignmentProposals,
  type AssignPerson,
  type AssignTask,
} from "../../../shared/utils/assistant";
import { askModel, assistantGate } from "../../utils/assistant";

/**
 * Director only. For tasks nobody owns, the AI proposes who should take each
 * one, from the people on that project and their real load. Nothing is
 * assigned here: each proposal is applied only when the Director presses Cakto.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor, apiKey, model } = await assistantGate(event);
  const team: any = await event.$fetch("/api/capacity");
  const unassigned = team.risks.unassigned as { id: string }[];
  const asOf = new Date().toISOString();
  if (!unassigned.length) return { proposals: [], total: 0, shown: 0, asOf };

  const details = await admin
    .from("work_items")
    .select("id,category,priority,estimated_hours,due_date")
    .in(
      "id",
      unassigned.map((t) => t.id),
    );
  if (details.error)
    throw createError({ statusCode: 503, message: "Detyrat nuk u ngarkuan." });
  const extra = new Map((details.data as any[]).map((d) => [d.id, d]));
  const projectName = new Map(
    (team.projects as { id: string; name: string }[]).map((p) => [
      p.id,
      p.name,
    ]),
  );
  // The most urgent first; tasks without a deadline last.
  const tasks: AssignTask[] = (team.risks.unassigned as any[])
    .map((t) => {
      const d = extra.get(t.id);
      return {
        id: t.id,
        number: t.number,
        title: t.title,
        projectId: t.projectId,
        projectName: projectName.get(t.projectId) || "—",
        category: d?.category ?? null,
        priority: d?.priority ?? null,
        estimatedHours:
          d?.estimated_hours === null || d?.estimated_hours === undefined
            ? null
            : Number(d.estimated_hours),
        dueDate: d?.due_date ?? null,
      };
    })
    .sort((a, b) => (a.dueDate ?? "9999").localeCompare(b.dueDate ?? "9999"));
  const people: AssignPerson[] = (team.people as any[]).map((p) => ({
    id: p.id,
    name: p.name,
    position: p.position,
    projectIds: p.projectIds,
    anyProject: p.anyProject,
    skills: p.skills,
    openTasks: p.openTasks,
    weeks: (p.weeks as any[]).slice(0, 2).map((w) => ({
      availableHours: w.availableHours,
      plannedHours: w.plannedHours,
      allocationPercent: w.allocationPercent,
      state: w.state,
    })),
  }));

  const { data, index } = assignmentData(
    tasks,
    people,
    team.skillNeeds,
    team.today,
  );
  const answer = await askModel(
    admin,
    actor.id,
    apiKey,
    model,
    "Propozim përgjegjësish për detyrat pa pronar",
    assignmentRequest(data, model),
  );
  if (!answer)
    throw createError({
      statusCode: 422,
      message: "AI nuk dha përgjigje. Provo përsëri.",
    });
  return {
    proposals: parseAssignmentProposals(answer.text, index),
    total: tasks.length,
    shown: index.size,
    asOf,
  };
});
