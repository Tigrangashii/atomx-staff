import { DEFAULT_MODEL } from "../../../shared/utils/assistant";
import { requireDirector, strategyContext } from "../../utils/strategy";

/** Whether the AI is set up. The key is only reported as present or absent. */
export default defineEventHandler(async (event) => {
  const { actor } = await strategyContext(event);
  requireDirector(actor);
  const config = useRuntimeConfig(event);
  return {
    ai: {
      configured: Boolean(config.openrouterApiKey),
      model: String(config.openrouterModel || DEFAULT_MODEL),
    },
  };
});
