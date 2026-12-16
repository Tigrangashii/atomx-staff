import {
  parseRiskProposals,
  riskProposalRequest,
} from "../../../shared/utils/assistant";
import {
  askModel,
  assistantGate,
  loadAssistantData,
} from "../../utils/assistant";

/**
 * Director only. The AI suggests risks; nothing is saved here. Each proposal
 * reaches the register only when the Director reviews it and presses save.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor, apiKey, model } = await assistantGate(event);
  const { data, projects, riskTitles, asOf } = await loadAssistantData(
    event,
    admin,
  );
  const answer = await askModel(
    admin,
    actor.id,
    apiKey,
    model,
    "Propozim rreziqesh për regjistrin",
    riskProposalRequest(data, model),
  );
  if (!answer)
    throw createError({
      statusCode: 422,
      message: "AI nuk dha përgjigje. Provo përsëri.",
    });
  return {
    proposals: parseRiskProposals(answer.text, riskTitles, projects),
    asOf,
  };
});
