<script setup lang="ts">
import {
  isPhaseOverdue,
  PHASE_STATUSES,
  PHASE_TRANSITIONS,
  phaseNeedsReason,
  PROJECT_DECISIONS,
  type PhaseStatus,
  type ProjectDecision,
} from "~~/shared/utils/lifecycle";
import { formatDateSq, formatDateTimeSq } from "~~/shared/utils/okr";
import type { Deliverable, LifecycleData, Phase } from "~/types/lifecycle";

const props = defineProps<{ projectId: string }>();
const data = ref<LifecycleData | null>(null);
const failed = ref(false);
const busy = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const openPhase = ref<string | null>(null);
const newPhase = ref("");
const END = "end";
/** Where the new phase goes: at the end, first ("0"), or after a position. */
const newPhasePlace = ref(END);
const newDeliverable = ref("");
const templateId = ref<string | undefined>(undefined);
const base = computed(() => `/api/projects/${props.projectId}`);

async function load() {
  failed.value = false;
  try {
    data.value = await $fetch<LifecycleData>(`${base.value}/lifecycle`);
    templateId.value = data.value.templates[0]?.id;
  } catch (error) {
    failed.value = true;
    errorMessage.value = apiErrorMessage(error, "Fazat nuk u ngarkuan.");
  }
}
onMounted(load);

async function saved(message: string) {
  errorMessage.value = "";
  successMessage.value = "";
  await load();
  if (!failed.value) successMessage.value = message;
}
async function run(action: () => Promise<unknown>, done: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await action();
    await saved(done);
    return true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Veprimi dështoi.");
    return false;
  } finally {
    busy.value = false;
  }
}

const applyTemplate = () =>
  run(
    () =>
      $fetch(`${base.value}/lifecycle`, {
        method: "POST",
        body: { templateId: templateId.value },
      }),
    "Fazat u krijuan nga shablloni.",
  );
async function addPhase() {
  const ok = await run(
    () =>
      $fetch(`${base.value}/phases`, {
        method: "POST",
        body: {
          name: newPhase.value,
          after:
            newPhasePlace.value === END ? null : Number(newPhasePlace.value),
        },
      }),
    "Faza u shtua.",
  );
  if (ok) {
    newPhase.value = "";
    newPhasePlace.value = END;
  }
}
const placeOptions = computed(() => [
  { value: END, label: "Në fund" },
  { value: "0", label: "Në fillim" },
  ...(data.value?.phases || []).slice(0, -1).map((p) => ({
    value: String(p.position),
    label: `Pas: ${p.position}. ${p.name}`,
  })),
]);
async function addDeliverable(phase: Phase) {
  const ok = await run(
    () =>
      $fetch(`${base.value}/phases/${phase.id}/deliverables`, {
        method: "POST",
        body: { title: newDeliverable.value },
      }),
    "Dorëzimi u shtua.",
  );
  if (ok) newDeliverable.value = "";
}
const reopenDeliverable = (d: Deliverable) =>
  run(
    () =>
      $fetch(`${base.value}/deliverables/${d.id}`, {
        method: "PATCH",
        body: { done: false, revision: d.revision },
      }),
    "Dorëzimi u rihap.",
  );

const phaseModal = ref(false);
const editing = ref<Phase | null>(null);
const deliverableModal = ref(false);
const marking = ref<Deliverable | null>(null);
function edit(phase: Phase) {
  editing.value = phase;
  phaseModal.value = true;
}
function mark(d: Deliverable) {
  marking.value = d;
  deliverableModal.value = true;
}

const reason = reactive({
  open: false,
  title: "",
  description: "",
  confirmLabel: "",
  confirmColor: "primary" as "primary" | "error" | "success",
  required: false,
  submit: async (_: string) => {},
});
function actionLabel(from: PhaseStatus, to: PhaseStatus) {
  if (to === "in_progress")
    return from === "completed"
      ? "Rihap"
      : from === "paused"
        ? "Vazhdo"
        : "Fillo";
  if (to === "completed") return "Përfundo";
  if (to === "paused") return "Pauzo";
  if (to === "skipped") return "Anashkalo";
  return "Rikthe";
}
function changeStatus(phase: Phase, to: PhaseStatus) {
  const label = actionLabel(phase.status, to);
  Object.assign(reason, {
    open: true,
    title: `${label}: ${phase.name}`,
    description: "Ndryshimi ruhet në historinë e projektit.",
    confirmLabel: label,
    confirmColor: to === "skipped" ? "error" : "primary",
    required: phaseNeedsReason(phase.status, to),
    submit: async (text: string) => {
      await $fetch(`${base.value}/phases/${phase.id}/status`, {
        method: "PATCH",
        body: { status: to, reason: text, revision: phase.revision },
      });
      await saved("Statusi i fazës u përditësua.");
    },
  });
}
function decide(decision: ProjectDecision) {
  Object.assign(reason, {
    open: true,
    title: `Vendim: ${PROJECT_DECISIONS[decision]}`,
    description: ["pause", "terminate"].includes(decision)
      ? "Fazat në proces do të pauzohen. Arsyeja ruhet përgjithmonë."
      : "Vendimi dhe arsyeja ruhen përgjithmonë.",
    confirmLabel: "Regjistro vendimin",
    confirmColor: decision === "terminate" ? "error" : "primary",
    required: true,
    submit: async (text: string) => {
      await $fetch(`${base.value}/decisions`, {
        method: "POST",
        body: { decision, reason: text },
      });
      await saved("Vendimi u regjistrua.");
    },
  });
}

const statusColor: Record<
  PhaseStatus,
  "neutral" | "primary" | "warning" | "success"
> = {
  not_started: "neutral",
  in_progress: "primary",
  paused: "warning",
  completed: "success",
  skipped: "neutral",
};
const doneCount = (p: Phase) => p.deliverables.filter((d) => d.done).length;
const isOpen = (p: Phase) => !["completed", "skipped"].includes(p.status);
const canMark = (p: Phase) =>
  isOpen(p) && (data.value?.canManage || p.owner_id === data.value?.actorId);
const money = (value: number | null, currency: string) =>
  value === null
    ? "e panjohur"
    : `${value.toLocaleString("de-CH", { minimumFractionDigits: 2 })} ${currency}`;
const completed = computed(
  () => data.value?.phases.filter((p) => p.status === "completed").length || 0,
);
</script>

<template>
  <UCard class="hr-card">
    <template #header>
      <div class="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 class="font-semibold text-highlighted">Cikli i jetës</h2>
          <p v-if="data?.phases.length" class="text-xs text-muted">
            {{ completed }} nga {{ data.phases.length }} faza të përfunduara.
            Fazat mund të ecin paralelisht.
          </p>
        </div>
        <div
          v-if="data?.canManage && data.phases.length"
          class="flex flex-wrap gap-1"
        >
          <UButton
            v-for="(label, key) in PROJECT_DECISIONS"
            :key="key"
            size="xs"
            variant="outline"
            :color="key === 'terminate' ? 'error' : 'neutral'"
            :label="label"
            @click="decide(key)"
          />
        </div>
      </div>
    </template>

    <div v-if="failed" class="space-y-2 text-sm">
      <p class="text-muted">Fazat nuk u ngarkuan.</p>
      <UButton
        size="sm"
        variant="outline"
        label="Provo përsëri"
        @click="load"
      />
    </div>
    <USkeleton v-else-if="!data" class="h-24 w-full" />
    <div v-else class="space-y-4">
      <div v-if="!data.phases.length" class="space-y-3 text-sm">
        <p class="text-muted">Ky projekt ende nuk ka faza.</p>
        <div
          v-if="data.canManage && data.templates.length"
          class="flex flex-wrap gap-2"
        >
          <USelect
            v-model="templateId"
            :items="data.templates.map((t) => ({ value: t.id, label: t.name }))"
            class="w-full sm:w-80"
            aria-label="Shablloni"
          />
          <UButton
            label="Krijo fazat"
            :loading="busy"
            :disabled="!templateId"
            @click="applyTemplate"
          />
        </div>
        <p v-else-if="data.canManage" class="text-xs text-muted">
          Për këtë lloj projekti nuk ka shabllon. Shto fazat një nga një, ose
          ndrysho llojin e projektit.
        </p>
      </div>

      <ol
        v-else
        class="divide-y divide-default rounded-lg border border-default"
      >
        <li v-for="p in data.phases" :key="p.id">
          <button
            type="button"
            class="flex w-full flex-wrap items-center gap-2 p-3 text-left text-sm hover:bg-elevated/50"
            :aria-expanded="openPhase === p.id"
            @click="openPhase = openPhase === p.id ? null : p.id"
          >
            <UIcon
              :name="
                openPhase === p.id
                  ? 'i-lucide-chevron-down'
                  : 'i-lucide-chevron-right'
              "
              class="size-4 shrink-0 text-muted"
            />
            <span class="min-w-0 flex-1 font-medium text-highlighted">
              {{ p.position }}. {{ p.name }}
            </span>
            <UBadge
              v-if="isPhaseOverdue(p, data.today)"
              color="error"
              variant="subtle"
              >Me vonesë</UBadge
            >
            <span class="text-xs text-muted"
              >{{ doneCount(p) }}/{{ p.deliverables.length }} dorëzime</span
            >
            <UBadge :color="statusColor[p.status]" variant="subtle">
              {{ PHASE_STATUSES[p.status] }}
            </UBadge>
          </button>

          <div v-if="openPhase === p.id" class="space-y-4 px-4 pb-4 text-sm">
            <dl class="grid gap-3 sm:grid-cols-3">
              <div>
                <dt class="text-xs text-muted">Përgjegjësi</dt>
                <dd>{{ p.owner_id ? data.people[p.owner_id] : "—" }}</dd>
              </div>
              <div>
                <dt class="text-xs text-muted">Plani</dt>
                <dd>
                  {{ formatDateSq(p.planned_start) }} –
                  {{ formatDateSq(p.planned_end) }}
                </dd>
              </div>
              <div>
                <dt class="text-xs text-muted">Realizimi</dt>
                <dd>
                  {{ formatDateSq(p.actual_start) }} –
                  {{ formatDateSq(p.actual_end) }}
                </dd>
              </div>
              <template v-if="data.canManage">
                <div>
                  <dt class="text-xs text-muted">Buxheti i aprovuar</dt>
                  <dd>
                    {{
                      p.finance
                        ? money(p.finance.approved_budget, p.finance.currency)
                        : "i panjohur"
                    }}
                  </dd>
                </div>
                <div>
                  <dt class="text-xs text-muted">Kostoja aktuale</dt>
                  <dd>
                    {{
                      p.finance
                        ? money(p.finance.actual_cost, p.finance.currency)
                        : "e panjohur"
                    }}
                  </dd>
                </div>
              </template>
            </dl>
            <template
              v-for="[label, text] in [
                ['Kriteret e hyrjes', p.entry_criteria],
                ['Kriteret e daljes', p.exit_criteria],
                ['Kriteret e suksesit', p.success_criteria],
                ['Varësitë', p.dependencies],
                ['Rreziqet', p.risks],
                ['Arsyeja e statusit', p.status_reason],
              ]"
              :key="label!"
            >
              <div v-if="text">
                <p class="text-xs text-muted">{{ label }}</p>
                <p class="whitespace-pre-wrap">{{ text }}</p>
              </div>
            </template>

            <ul class="space-y-2">
              <li
                v-for="d in p.deliverables"
                :key="d.id"
                class="flex items-start gap-2"
              >
                <UIcon
                  :name="d.done ? 'i-lucide-circle-check' : 'i-lucide-circle'"
                  :class="d.done ? 'text-success' : 'text-muted'"
                  class="mt-0.5 size-4 shrink-0"
                />
                <div class="min-w-0 flex-1">
                  <p>{{ d.title }}</p>
                  <p v-if="d.done" class="text-xs text-muted">
                    {{ d.done_by ? data.people[d.done_by] : "" }}:
                    {{ d.evidence_note }}
                    <a
                      v-if="d.evidence_url"
                      :href="d.evidence_url"
                      target="_blank"
                      rel="noopener noreferrer"
                      class="text-primary underline"
                      >evidenca</a
                    >
                  </p>
                </div>
                <template v-if="canMark(p)">
                  <UButton
                    v-if="!d.done"
                    size="xs"
                    variant="outline"
                    label="Kryer"
                    @click="mark(d)"
                  />
                  <UButton
                    v-else
                    size="xs"
                    variant="ghost"
                    color="neutral"
                    label="Rihap"
                    :disabled="busy"
                    @click="reopenDeliverable(d)"
                  />
                </template>
              </li>
            </ul>

            <div v-if="data.canManage && isOpen(p)" class="flex gap-2">
              <UInput
                v-model="newDeliverable"
                class="flex-1"
                :maxlength="200"
                placeholder="Dorëzim i ri"
              />
              <UButton
                variant="outline"
                label="Shto"
                :disabled="newDeliverable.trim().length < 2 || busy"
                @click="addDeliverable(p)"
              />
            </div>
            <div v-if="data.canManage" class="flex flex-wrap gap-2">
              <UButton
                size="sm"
                variant="outline"
                icon="i-lucide-pencil"
                label="Edito"
                @click="edit(p)"
              />
              <UButton
                v-for="to in PHASE_TRANSITIONS[p.status]"
                :key="to"
                size="sm"
                :variant="to === 'skipped' ? 'ghost' : 'solid'"
                :color="to === 'skipped' ? 'error' : 'primary'"
                :label="actionLabel(p.status, to)"
                @click="changeStatus(p, to)"
              />
            </div>
          </div>
        </li>
      </ol>

      <div v-if="data.canManage" class="flex flex-wrap gap-2">
        <UInput
          v-model="newPhase"
          class="flex-1 sm:max-w-sm"
          :maxlength="160"
          placeholder="Emri i fazës së re"
        />
        <USelect
          v-model="newPhasePlace"
          :items="placeOptions"
          class="w-full sm:w-72"
          aria-label="Ku të vendoset faza"
        />
        <UButton
          variant="outline"
          icon="i-lucide-plus"
          label="Shto fazë"
          :disabled="newPhase.trim().length < 2 || busy"
          @click="addPhase"
        />
      </div>

      <div v-if="data.decisions.length" class="text-sm">
        <p class="mb-1 text-xs font-medium uppercase text-muted">Vendimet</p>
        <ul class="space-y-1">
          <li v-for="d in data.decisions" :key="d.id">
            <strong>{{ PROJECT_DECISIONS[d.decision] }}</strong> ·
            {{ d.reason }}
            <span class="text-xs text-muted">
              — {{ d.decided_by_name }}, {{ formatDateTimeSq(d.decided_at) }}
            </span>
          </li>
        </ul>
      </div>
    </div>

    <ProjectsPhaseModal
      v-model:open="phaseModal"
      :project-id="projectId"
      :phase="editing"
      :owners="data?.owners || []"
      @saved="saved('Faza u ruajt.')"
    />
    <ProjectsDeliverableModal
      v-model:open="deliverableModal"
      :project-id="projectId"
      :deliverable="marking"
      @saved="saved('Dorëzimi u shënua si i kryer.')"
    />
    <StrategyReasonModal
      v-model:open="reason.open"
      :title="reason.title"
      :description="reason.description"
      :confirm-label="reason.confirmLabel"
      :confirm-color="reason.confirmColor"
      :reason-required="reason.required"
      :submit="reason.submit"
    />
  </UCard>
</template>
