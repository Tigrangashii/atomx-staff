import {
  projectProgressContext,
  projectProgressDbError,
} from "../../../utils/project-progress";
import {
  currentProgressMonth,
  isProgressMonth,
  isProgressPercentage,
  type MonthlyProgressEntry,
} from "../../../../shared/utils/project-progress";

export default defineEventHandler(
  async (event): Promise<MonthlyProgressEntry> => {
    const { admin, actor, project, canWrite } =
      await projectProgressContext(event);
    if (!canWrite)
      throw createError({
        statusCode: 403,
        message: "Vetëm HR mund të raportojë progresin për projektet aktive.",
      });
    const body = await readBody(event);
    if (!isProgressMonth(body?.month) || body.month > currentProgressMonth())
      throw createError({
        statusCode: 400,
        message: "Zgjidh një muaj të vlefshëm, jo në të ardhmen.",
      });
    if (
      !isProgressPercentage(body?.percentage) ||
      !Number.isInteger(body?.expectedRevision) ||
      body.expectedRevision < 0
    )
      throw createError({
        statusCode: 400,
        message:
          "Progresi duhet të jetë 0–100 me deri dy shifra pas presjes; versioni duhet të jetë i vlefshëm.",
      });
    const { data, error } = await admin.rpc("project_record_monthly_progress", {
      p_actor: actor.id,
      p_project: project.id,
      p_month: body.month,
      p_percentage: body.percentage,
      p_expected_revision: body.expectedRevision,
    });
    if (error) projectProgressDbError(error);
    return data as MonthlyProgressEntry;
  },
);
