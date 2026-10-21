import { hrActor } from "../../utils/hr";
export default defineEventHandler(async (event) => {
  const { actor } = await hrActor(event);
  return {
    role: actor.role,
    actorId: actor.id,
  };
});
