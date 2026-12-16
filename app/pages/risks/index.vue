<script setup lang="ts">
import { formatMoney } from "~~/shared/utils/finance";
import {
  DECISION_STATUSES,
  isActiveRisk,
  RISK_CATEGORIES,
  RISK_LEVELS,
  RISK_STATUSES,
  riskLevel,
  type RiskCategory,
  type RiskStatus,
} from "~~/shared/utils/management";
import { formatDateSq } from "~~/shared/utils/okr";
import type { Decision, Register, Risk } from "~/types/governance";

definePageMeta({ middleware: ["auth"] });

const route = useRoute();
const data = ref<Register | null>(null);
const loading = ref(true);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const tab = ref(route.query.tab === "decisions" ? "decisions" : "risks");

async function load() {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/governance")) as unknown as Register;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Regjistri nuk u ngarkua.");
  } finally {
    loading.value = false;
  }
}
onMounted(load);
// A saved proposal leaves the list; closing the form without saving keeps it.
async function savedRisk(message: string) {
  if (reviewing.value) dismiss(reviewing.value);
  reviewing.value = null;
  prefill.value = null;
  await saved(message);
}
async function saved(message: string) {
  successMessage.value = "";
  await load();
  if (!errorMessage.value) successMessage.value = message;
}

// Open risks first, most severe on top.
const risks = computed(() =>
  [...(data.value?.risks || [])].sort(
    (a, b) =>
      Number(isActiveRisk(b.status)) - Number(isActiveRisk(a.status)) ||
      b.probability * b.impact - a.probability * a.impact,
  ),
);

type Proposal = {
  title: string;
  category: RiskCategory;
  description: string;
  probability: number;
  impact: number;
  mitigation: string;
  reason: string;
  projectId: string | null;
};
// Suggestions from the AI. They are not saved: each one is reviewed first.
const proposals = ref<Proposal[] | null>(null);
const suggesting = ref(false);
const prefill = ref<Partial<Risk> | null>(null);
const reviewing = ref<Proposal | null>(null);
async function suggest() {
  suggesting.value = true;
  errorMessage.value = "";
  try {
    const result = await $fetch<{ proposals: Proposal[] }>(
      "/api/assistant/risks",
      { method: "POST" },
    );
    proposals.value = result.proposals;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "AI nuk propozoi dot.");
  } finally {
    suggesting.value = false;
  }
}
function review(p: Proposal) {
  reviewing.value = p;
  prefill.value = {
    title: p.title,
    category: p.category,
    description: p.description,
    project_id: p.projectId,
    probability: p.probability,
    impact: p.impact,
    mitigation: p.mitigation,
  };
  openRisk(null);
}
const dismiss = (p: Proposal) =>
  (proposals.value = (proposals.value || []).filter((x) => x !== p));

const riskOpen = ref(false);
watch(riskOpen, (isOpen) => {
  if (!isOpen) setTimeout(() => (reviewing.value = null), 300);
});
const decisionOpen = ref(false);
const editingRisk = ref<Risk | null>(null);
const editingDecision = ref<Decision | null>(null);
function openRisk(r: Risk | null) {
  // A new risk typed by hand starts empty; only a proposal pre-fills it.
  if (!reviewing.value) prefill.value = null;
  editingRisk.value = r;
  riskOpen.value = true;
}
function openDecision(d: Decision | null) {
  editingDecision.value = d;
  decisionOpen.value = true;
}

const reason = reactive({
  open: false,
  title: "",
  required: true,
  color: "primary" as "primary" | "error" | "success",
  submit: async (_: string) => {},
});
function riskStatus(r: Risk, status: RiskStatus) {
  Object.assign(reason, {
    open: true,
    title: `${RISK_STATUSES[status]}: ${r.title}`,
    required: ["accepted", "closed"].includes(status),
    color: "primary",
    submit: async (text: string) => {
      await $fetch("/api/governance/save", {
        method: "POST",
        body: {
          action: "risk_status",
          id: r.id,
          revision: r.revision,
          status,
          reason: text,
        },
      });
      await saved("Statusi u ndryshua.");
    },
  });
}
function decide(d: Decision, status: "approved" | "rejected") {
  Object.assign(reason, {
    open: true,
    title: `${status === "approved" ? "Aprovo" : "Refuzo"}: ${d.title}`,
    required: status === "rejected",
    color: status === "approved" ? "success" : "error",
    submit: async (text: string) => {
      await $fetch("/api/governance/save", {
        method: "POST",
        body: {
          action: "decide",
          id: d.id,
          revision: d.revision,
          status,
          reason: text,
        },
      });
      await saved(
        status === "approved" ? "Vendimi u aprovua." : "Vendimi u refuzua.",
      );
    },
  });
}
const nextStatuses = (r: Risk): RiskStatus[] => {
  const mine = r.owner_id === data.value?.actorId;
  const all: RiskStatus[] = data.value?.isDirector
    ? ["open", "mitigating", "accepted", "closed"]
    : mine && isActiveRisk(r.status)
      ? ["open", "mitigating"]
      : [];
  return all.filter((s) => s !== r.status);
};
const levelColor = {
  critical: "error",
  medium: "warning",
  low: "neutral",
} as const;
const decisionColor = {
  proposed: "warning",
  approved: "success",
  rejected: "error",
} as const;
const projectName = (id: string | null) =>
  data.value?.projects.find((p) => p.id === id)?.name || "Kompania";
const person = (id: string | null) => (id && data.value?.people[id]) || "—";
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Rreziqet dhe vendimet"
      description="Çfarë mund të shkojë keq, dhe çfarë është vendosur e pse."
      icon="i-lucide-shield-alert"
    >
      <template v-if="data?.canPropose">
        <UButton
          v-if="tab === 'risks' && data.isDirector"
          variant="outline"
          icon="i-lucide-sparkles"
          label="Analizo rreziqet"
          :loading="suggesting"
          @click="suggest"
        />
        <UButton
          v-if="tab === 'risks' && data.isDirector"
          icon="i-lucide-plus"
          label="Rrezik i ri"
          @click="openRisk(null)"
        />
        <UButton
          v-else
          icon="i-lucide-plus"
          label="Propozo vendim"
          @click="openDecision(null)"
        />
      </template>
    </HrPageHeader>

    <USkeleton v-if="loading" class="h-64 w-full" />
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>
    <template v-else>
      <div
        class="flex w-fit gap-1 rounded-lg bg-elevated p-1"
        role="group"
        aria-label="Pamja"
      >
        <button
          v-for="t in [
            { key: 'risks', label: `Rreziqet (${data.risks.length})` },
            { key: 'decisions', label: `Vendimet (${data.decisions.length})` },
          ]"
          :key="t.key"
          type="button"
          class="rounded-md px-3 py-1.5 text-sm font-medium"
          :class="
            tab === t.key
              ? 'bg-default text-highlighted shadow-sm'
              : 'text-muted hover:text-default'
          "
          :aria-pressed="tab === t.key"
          @click="tab = t.key"
        >
          {{ t.label }}
        </button>
      </div>

      <template v-if="tab === 'risks'">
        <section
          v-if="proposals"
          class="space-y-3 rounded-2xl border border-primary/30 bg-primary/5 p-4"
          aria-labelledby="proposals-title"
        >
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2
                id="proposals-title"
                class="flex items-center gap-2 font-semibold text-highlighted"
              >
                <UIcon name="i-lucide-sparkles" class="size-4 text-primary" />
                Propozime nga AI
              </h2>
              <p class="text-xs text-muted">
                Janë vetëm sugjerime nga të dhënat e aplikacionit. Asgjë nuk
                ruhet derisa ti ta shqyrtosh dhe ta shtosh.
              </p>
            </div>
            <UButton
              size="xs"
              color="neutral"
              variant="ghost"
              label="Mbyll"
              @click="proposals = null"
            />
          </div>
          <p v-if="!proposals.length" class="text-sm text-muted">
            AI nuk gjeti rrezik të ri që mbështetet nga të dhënat.
          </p>
          <ul v-else class="space-y-3">
            <li
              v-for="p in proposals"
              :key="p.title"
              class="space-y-2 rounded-xl border border-default bg-default p-4"
            >
              <div class="flex flex-wrap items-start gap-3">
                <span
                  class="grid size-10 shrink-0 place-items-center rounded-lg bg-elevated text-sm font-bold"
                  :title="`Gjasa ${p.probability} × ndikimi ${p.impact}`"
                  >{{ p.probability * p.impact }}</span
                >
                <div class="min-w-0 flex-1">
                  <p class="font-medium text-highlighted">{{ p.title }}</p>
                  <p class="text-xs text-muted">
                    {{ RISK_CATEGORIES[p.category] }} ·
                    {{ projectName(p.projectId) }}
                  </p>
                </div>
              </div>
              <p v-if="p.description" class="text-sm">{{ p.description }}</p>
              <p class="text-sm text-muted">
                <strong>Pse:</strong> {{ p.reason }}
              </p>
              <p v-if="p.mitigation" class="text-sm text-muted">
                <strong>Masa e propozuar:</strong> {{ p.mitigation }}
              </p>
              <div class="flex flex-wrap gap-2">
                <UButton
                  size="sm"
                  icon="i-lucide-plus"
                  label="Shqyrto dhe shto"
                  @click="review(p)"
                />
                <UButton
                  size="sm"
                  color="neutral"
                  variant="ghost"
                  label="Hiqe"
                  @click="dismiss(p)"
                />
              </div>
            </li>
          </ul>
        </section>

        <UCard v-if="!risks.length" class="hr-card">
          <HrEmptyState
            icon="i-lucide-shield-check"
            :title="
              data.isDirector
                ? 'Asnjë rrezik i regjistruar'
                : 'Asnjë rrezik nuk të është caktuar'
            "
            :description="
              data.isDirector
                ? 'Regjistro çfarë mund ta vonojë ose dëmtojë punën.'
                : 'Rreziqet i regjistron Drejtori dhe kur të ta caktojë një, shfaqet këtu.'
            "
          />
        </UCard>
        <ul v-else class="space-y-3">
          <li
            v-for="r in risks"
            :key="r.id"
            class="rounded-xl border border-default bg-default p-4"
            :class="{ 'opacity-60': !isActiveRisk(r.status) }"
          >
            <div class="flex flex-wrap items-start gap-3">
              <span
                class="grid size-11 shrink-0 place-items-center rounded-lg text-sm font-bold"
                :class="
                  riskLevel(r.probability, r.impact).level === 'critical'
                    ? 'bg-error/15 text-error'
                    : riskLevel(r.probability, r.impact).level === 'medium'
                      ? 'bg-warning/15 text-warning'
                      : 'bg-elevated text-muted'
                "
                :title="`Gjasa ${r.probability} × ndikimi ${r.impact}`"
              >
                {{ r.probability * r.impact }}
              </span>
              <div class="min-w-0 flex-1">
                <p class="font-medium text-highlighted">{{ r.title }}</p>
                <p class="text-xs text-muted">
                  {{ RISK_CATEGORIES[r.category] }} ·
                  {{ projectName(r.project_id) }} · {{ person(r.owner_id) }}
                  <template v-if="r.review_on && isActiveRisk(r.status)">
                    ·
                    <span :class="{ 'text-error': r.review_on < data.today }">
                      rishikim {{ formatDateSq(r.review_on) }}
                    </span>
                  </template>
                </p>
                <p v-if="r.description" class="mt-1 text-sm">
                  {{ r.description }}
                </p>
                <p v-if="r.mitigation" class="mt-1 text-sm text-muted">
                  <strong>Masa:</strong> {{ r.mitigation }}
                </p>
                <p v-if="r.status_reason" class="mt-1 text-xs text-muted">
                  {{ r.status_reason }}
                </p>
              </div>
              <div class="flex flex-wrap gap-1">
                <UBadge
                  :color="levelColor[riskLevel(r.probability, r.impact).level]"
                  variant="subtle"
                >
                  {{ RISK_LEVELS[riskLevel(r.probability, r.impact).level] }}
                </UBadge>
                <UBadge color="neutral" variant="outline">
                  {{ RISK_STATUSES[r.status] }}
                </UBadge>
              </div>
            </div>
            <div
              v-if="data.isDirector || r.owner_id === data.actorId"
              class="mt-3 flex flex-wrap gap-2"
            >
              <UButton
                size="xs"
                variant="outline"
                icon="i-lucide-pencil"
                label="Edito"
                @click="openRisk(r)"
              />
              <UButton
                v-for="s in nextStatuses(r)"
                :key="s"
                size="xs"
                variant="ghost"
                color="neutral"
                :label="RISK_STATUSES[s]"
                @click="riskStatus(r, s)"
              />
            </div>
          </li>
        </ul>
      </template>

      <template v-else>
        <UCard v-if="!data.decisions.length" class="hr-card">
          <HrEmptyState
            icon="i-lucide-gavel"
            title="Asnjë vendim i regjistruar"
            description="Shkruaj vendimet e rëndësishme, që të dihet pse u morën."
          />
        </UCard>
        <ul v-else class="space-y-3">
          <li
            v-for="d in data.decisions"
            :key="d.id"
            class="rounded-xl border border-default bg-default p-4"
          >
            <div class="flex flex-wrap items-start justify-between gap-2">
              <p class="min-w-0 flex-1 font-medium text-highlighted">
                {{ d.title }}
              </p>
              <UBadge :color="decisionColor[d.status]" variant="subtle">
                {{ DECISION_STATUSES[d.status] }}
              </UBadge>
            </div>
            <p class="text-xs text-muted">
              {{ projectName(d.project_id) }} · propozoi
              {{ person(d.created_by) }}
              <template v-if="d.owner_id">
                · zbaton {{ person(d.owner_id) }}</template
              >
              <template v-if="d.decided_on">
                · vendosur {{ formatDateSq(d.decided_on) }}</template
              >
            </p>
            <p class="mt-2 text-sm">{{ d.context }}</p>
            <p v-if="d.alternatives" class="mt-1 text-sm text-muted">
              <strong>Alternativat:</strong> {{ d.alternatives }}
            </p>
            <p v-if="d.financial_impact !== null" class="mt-1 text-sm">
              <strong>Ndikimi financiar:</strong>
              {{ formatMoney(d.financial_impact, d.currency || "EUR") }}
            </p>
            <p v-if="d.decision_note" class="mt-1 text-sm text-muted">
              <strong>Shënim:</strong> {{ d.decision_note }}
            </p>
            <a
              v-if="d.evidence_url"
              :href="d.evidence_url"
              target="_blank"
              rel="noopener noreferrer"
              class="text-xs text-primary underline"
              >Dëshmia</a
            >
            <div
              v-if="d.status === 'proposed'"
              class="mt-3 flex flex-wrap gap-2"
            >
              <template v-if="data.isDirector">
                <UButton
                  size="sm"
                  color="success"
                  icon="i-lucide-check"
                  label="Aprovo"
                  @click="decide(d, 'approved')"
                />
                <UButton
                  size="sm"
                  color="error"
                  variant="outline"
                  icon="i-lucide-x"
                  label="Refuzo"
                  @click="decide(d, 'rejected')"
                />
              </template>
              <UButton
                v-if="data.isDirector || d.created_by === data.actorId"
                size="sm"
                variant="ghost"
                color="neutral"
                label="Edito"
                @click="openDecision(d)"
              />
            </div>
          </li>
        </ul>
      </template>

      <GovernanceRiskModal
        v-model:open="riskOpen"
        :data="data"
        :risk="editingRisk"
        :prefill="prefill"
        @saved="savedRisk"
      />
      <GovernanceDecisionModal
        v-model:open="decisionOpen"
        :data="data"
        :decision="editingDecision"
        @saved="saved"
      />
      <StrategyReasonModal
        v-model:open="reason.open"
        :title="reason.title"
        description="Shënimi ruhet në histori."
        confirm-label="Konfirmo"
        :confirm-color="reason.color"
        :reason-required="reason.required"
        :submit="reason.submit"
      />
    </template>
  </section>
</template>
