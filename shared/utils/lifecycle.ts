export const PHASE_STATUSES = {
  not_started: "Pa filluar",
  in_progress: "Në proces",
  paused: "E pauzuar",
  completed: "E përfunduar",
  skipped: "E anashkaluar",
} as const;
export type PhaseStatus = keyof typeof PHASE_STATUSES;

export const PROJECT_DECISIONS = {
  proceed: "Vazhdo",
  pause: "Pauzo",
  pivot: "Ndrysho drejtim (pivot)",
  terminate: "Ndërprit",
} as const;
export type ProjectDecision = keyof typeof PROJECT_DECISIONS;

/** Allowed next statuses; mirrors public.lifecycle_set_phase_status. */
export const PHASE_TRANSITIONS: Record<PhaseStatus, PhaseStatus[]> = {
  not_started: ["in_progress", "skipped"],
  in_progress: ["completed", "paused", "skipped"],
  paused: ["in_progress", "skipped"],
  completed: ["in_progress"],
  skipped: ["not_started"],
};

export function phaseNeedsReason(from: PhaseStatus, to: PhaseStatus) {
  return (
    to === "paused" ||
    to === "skipped" ||
    from === "completed" ||
    from === "skipped"
  );
}

/** An unfinished phase whose planned end is already past. */
export function isPhaseOverdue(
  phase: { status: PhaseStatus; planned_end: string | null },
  today: string,
) {
  return (
    phase.planned_end !== null &&
    phase.planned_end < today &&
    phase.status !== "completed" &&
    phase.status !== "skipped"
  );
}
