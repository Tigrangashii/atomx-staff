import { assistantRequest, MAX_TURNS } from "../../../shared/utils/assistant";
import {
  askModel,
  assistantGate,
  loadAssistantData,
} from "../../utils/assistant";
import { optionalText } from "../../utils/strategy";

/**
 * Director only. The AI gets a summary of the panel and the question; it has no
 * tools and no database access, so it cannot change anything.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor, apiKey, model } = await assistantGate(event);
  const body = await readBody(event);
  const question = optionalText(body?.question, 1000, "Pyetja");
  if (!question || question.length < 3)
    throw createError({ statusCode: 400, message: "Shkruaj pyetjen." });

  // Earlier turns of this conversation, as the browser has them.
  const history = (Array.isArray(body?.history) ? body.history : [])
    .slice(-MAX_TURNS)
    .filter(
      (t: any) =>
        typeof t?.question === "string" &&
        typeof t?.answer === "string" &&
        t.question.trim() &&
        t.answer.trim(),
    )
    .map((t: any) => ({
      question: t.question.slice(0, 1000),
      answer: t.answer.slice(0, 8000),
    }));

  const { data, asOf } = await loadAssistantData(event, admin);
  const answer = await askModel(
    admin,
    actor.id,
    apiKey,
    model,
    question,
    assistantRequest(data, question, model, history),
  );
  if (!answer)
    throw createError({
      statusCode: 422,
      message: "AI nuk dha përgjigje për këtë pyetje. Formuloje ndryshe.",
    });
  return { answer: answer.text, truncated: answer.truncated, asOf };
});
