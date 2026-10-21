import {
  projectProgressContext,
  projectProgressDbError,
} from "../../../utils/project-progress";
import type {
  MonthlyProgress,
  ProjectProgressResponse,
} from "../../../../shared/utils/project-progress";

export default defineEventHandler(
  async (event): Promise<ProjectProgressResponse> => {
    const { admin, project, canWrite } = await projectProgressContext(event);
    const { data, error } = await admin
      .from("projects")
      .select("monthly_progress")
      .eq("id", project.id)
      .single();
    if (error) projectProgressDbError(error);
    if (!data)
      throw createError({ statusCode: 404, message: "Projekti nuk u gjet." });
    return {
      project,
      canWrite,
      monthlyProgress: data.monthly_progress as MonthlyProgress,
    };
  },
);
