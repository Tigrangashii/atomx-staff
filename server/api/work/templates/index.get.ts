import { requireDirector, strategyContext } from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const { data, error } = await admin
    .from("work_templates")
    .select("id,name,category,priority,estimated_hours,criteria")
    .order("name")
    .limit(200);
  if (error)
    throw createError({
      statusCode: 503,
      message: "Shabllonet nuk u ngarkuan.",
    });
  return data;
});
