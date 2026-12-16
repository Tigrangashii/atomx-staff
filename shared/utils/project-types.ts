export const PROJECT_TYPES = {
  internal_saas: "Produkt SaaS i brendshëm",
  internal_rnd: "Kërkim dhe zhvillim",
  client_software: "Projekt softueri për klient",
  maintenance_support: "Mirëmbajtje dhe mbështetje",
  strategic_partnership: "Partneritet strategjik",
  internal_operations: "Operacione të brendshme",
  marketing_campaign: "Fushatë marketingu",
} as const;

export type ProjectType = keyof typeof PROJECT_TYPES;
export const PROJECT_TYPE_KEYS = Object.keys(PROJECT_TYPES) as ProjectType[];
