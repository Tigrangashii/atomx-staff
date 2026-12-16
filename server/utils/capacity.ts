import type { H3Event } from "h3";
import { strategyContext } from "./strategy";

/** Team capacity is visible to the Director and HR only. */
export async function capacityContext(event: H3Event) {
  const context = await strategyContext(event);
  if (!["owner", "manager"].includes(context.actor.role))
    throw createError({
      statusCode: 403,
      message: "Vetëm Drejtori dhe HR e shohin kapacitetin.",
    });
  return context;
}
