import { serverSupabaseClient } from "#supabase/server";
import { todayInBudapest } from "../../../shared/utils/okr";
import { namesOf } from "../../utils/project-access";
import { strategyContext } from "../../utils/strategy";

/**
 * Tasks of every project the caller can see (RLS: assigned projects only for
 * employees), so teammates' work is visible next to their own.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const client = await serverSupabaseClient(event);
  const [items, projects] = await Promise.all([
    client
      .from("work_items")
      .select(
        "id,number,project_id,item_type,priority,title,status,assignee_id,reviewer_id,due_date,blocked_reason,revision",
      )
      .neq("status", "cancelled")
      .order("number")
      .limit(1000),
    client
      .from("projects")
      .select("id,name")
      .eq("is_active", true)
      .order("name"),
  ]);
  if (items.error || projects.error)
    throw createError({ statusCode: 503, message: "Detyrat nuk u ngarkuan." });
  const visible = new Set(projects.data.map((p) => p.id));
  const list = items.data.filter((i) => visible.has(i.project_id));
  return {
    actorId: actor.id,
    canManage: actor.role === "owner",
    today: todayInBudapest(),
    projects: projects.data,
    items: list,
    people: await namesOf(
      admin,
      list.map((i) => i.assignee_id),
    ),
  };
});
