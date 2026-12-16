/** Rules behind the Director's panel. Deterministic and explainable. */
export const RISK_CATEGORIES = {
  technical: "Teknik",
  financial: "Financiar",
  commercial: "Komercial",
  operational: "Operativ",
  security: "Sigurie",
  resource: "Burimesh",
} as const;
export type RiskCategory = keyof typeof RISK_CATEGORIES;

export const RISK_STATUSES = {
  open: "I hapur",
  mitigating: "Po trajtohet",
  accepted: "I pranuar",
  closed: "I mbyllur",
} as const;
export type RiskStatus = keyof typeof RISK_STATUSES;

export const DECISION_STATUSES = {
  proposed: "Pret aprovim",
  approved: "Aprovuar",
  rejected: "Refuzuar",
} as const;
export type DecisionStatus = keyof typeof DECISION_STATUSES;

export const CRITICAL = 15;
export function riskLevel(probability: number, impact: number) {
  const score = probability * impact;
  return {
    score,
    level:
      score >= CRITICAL
        ? ("critical" as const)
        : score >= 8
          ? ("medium" as const)
          : ("low" as const),
  };
}
export const RISK_LEVELS = {
  critical: "Kritik",
  medium: "Mesatar",
  low: "I ulët",
} as const;

export const isActiveRisk = (status: RiskStatus) =>
  status === "open" || status === "mitigating";

export type Health = "good" | "attention" | "risk";
export const HEALTH_NAMES: Record<Health, string> = {
  good: "Në rregull",
  attention: "Kërkon vëmendje",
  risk: "Në rrezik",
};

export interface ProjectSignals {
  overdueMilestones: number;
  blockedTasks: number;
  overdueTasks: number;
  criticalRisks: number;
  /** Share of the budget used; null when there is no budget. */
  budgetShare: number | null;
}

const n = (count: number, one: string, many: string) =>
  `${count} ${count === 1 ? one : many}`;

/** Health is never a percentage of finished tasks: it lists what is wrong. */
export function projectHealth(s: ProjectSignals) {
  const serious: string[] = [];
  const minor: string[] = [];
  if (s.overdueMilestones)
    serious.push(
      n(s.overdueMilestones, "milestone me vonesë", "milestones me vonesë"),
    );
  if (s.criticalRisks)
    serious.push(n(s.criticalRisks, "rrezik kritik", "rreziqe kritike"));
  if (s.budgetShare !== null && s.budgetShare > 1)
    serious.push("buxheti i tejkaluar");
  else if (s.budgetShare !== null && s.budgetShare > 0.85)
    minor.push(`buxheti ${Math.round(s.budgetShare * 100)}% i përdorur`);
  if (s.blockedTasks)
    minor.push(n(s.blockedTasks, "detyrë e bllokuar", "detyra të bllokuara"));
  if (s.overdueTasks)
    minor.push(n(s.overdueTasks, "detyrë me vonesë", "detyra me vonesë"));
  const health: Health = serious.length
    ? "risk"
    : minor.length
      ? "attention"
      : "good";
  return { health, reasons: [...serious, ...minor] };
}

export interface Priority {
  /** Lower is more urgent. */
  rank: number;
  title: string;
  detail: string;
  to: string;
}

export interface PriorityInput {
  criticalRisks: { title: string; owner: string }[];
  overdueMilestones: {
    title: string;
    project: string;
    projectId: string;
    days: number;
  }[];
  blockedTasks: {
    id: string;
    title: string;
    reason: string;
    projectId: string;
  }[];
  pendingDecisions: number;
  pendingMeasurements: number;
  reviews: number;
  offTrackObjectives: string[];
  runwayMonths: number | null;
  overloaded: string[];
  /** Active risks whose review date has passed. */
  overdueReviews?: { title: string; owner: string; days: number }[];
}

/** "What should management look at next", in a fixed, explainable order. */
export function priorities(input: PriorityInput): Priority[] {
  const list: Priority[] = [];
  if (input.runwayMonths !== null && input.runwayMonths < 6)
    list.push({
      rank: 1,
      title: `Paraja mjafton për ${input.runwayMonths} muaj`,
      detail: "Nën 6 muaj: planifiko financim ose shkurtime.",
      to: "/finance",
    });
  for (const r of input.criticalRisks)
    list.push({
      rank: 2,
      title: `Rrezik kritik: ${r.title}`,
      detail: `Përgjegjës: ${r.owner}`,
      to: "/risks",
    });
  for (const m of input.overdueMilestones)
    list.push({
      rank: 3,
      title: `${m.title} është ${n(m.days, "ditë", "ditë")} me vonesë`,
      detail: m.project,
      to: `/projects/${m.projectId}`,
    });
  for (const t of input.blockedTasks)
    list.push({
      rank: 4,
      title: `E bllokuar: ${t.title}`,
      detail: t.reason,
      to: `/projects/${t.projectId}?task=${t.id}`,
    });
  for (const r of input.overdueReviews || [])
    list.push({
      rank: 4.5,
      title: `Rreziku pa u rishikuar: ${r.title}`,
      detail: `${n(r.days, "ditë", "ditë")} pas datës · Përgjegjës: ${r.owner}`,
      to: "/risks",
    });
  if (input.pendingDecisions)
    list.push({
      rank: 5,
      title: n(
        input.pendingDecisions,
        "vendim pret aprovimin tënd",
        "vendime presin aprovimin tënd",
      ),
      detail: "Regjistri i vendimeve",
      to: "/risks?tab=decisions",
    });
  if (input.reviews)
    list.push({
      rank: 6,
      title: n(
        input.reviews,
        "detyrë pret shqyrtimin tënd",
        "detyra presin shqyrtimin tënd",
      ),
      detail: "Hapësira ime",
      to: "/my-work",
    });
  if (input.pendingMeasurements)
    list.push({
      rank: 7,
      title: n(
        input.pendingMeasurements,
        "matje pret verifikim",
        "matje presin verifikim",
      ),
      detail: "Strategjia",
      to: "/strategy",
    });
  for (const title of input.offTrackObjectives)
    list.push({
      rank: 8,
      title: `Objektiv jashtë rrugës: ${title}`,
      detail: "Progresi është shumë pas kohës së kaluar.",
      to: "/strategy",
    });
  if (input.overloaded.length)
    list.push({
      rank: 9,
      title: `Mbingarkuar: ${input.overloaded.join(", ")}`,
      detail: "Këtë javë",
      to: "/capacity",
    });
  return list.sort((a, b) => a.rank - b.rank);
}
