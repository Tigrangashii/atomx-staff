<script setup lang="ts">
import {
  formatDateSq,
  PERIOD_KINDS,
  type Measurement,
} from "~~/shared/utils/okr";
import type {
  KeyResultView,
  ObjectiveView,
  StrategyOverview,
} from "~/types/strategy";

definePageMeta({ middleware: ["auth"] });

const route = useRoute();
const router = useRouter();
const overview = ref<StrategyOverview | null>(null);
const loading = ref(true);
const loadFailed = ref(false);
const toast = useToast();
function notifySuccess(title: string) {
  toast.add({ title, color: "success", icon: "i-lucide-circle-check" });
}
function notifyError(description: string) {
  toast.add({
    title: "Gabim",
    description,
    color: "error",
    icon: "i-lucide-circle-alert",
  });
}

const periodId = computed({
  get: () => overview.value?.period?.id || "",
  set: (id: string) => {
    router.replace({ query: { ...route.query, period: id } });
  },
});

let loadVersion = 0;
async function load(): Promise<boolean> {
  const version = ++loadVersion;
  loading.value = !overview.value;
  loadFailed.value = false;
  try {
    const period =
      typeof route.query.period === "string" ? route.query.period : undefined;
    const data = await $fetch<StrategyOverview>("/api/strategy/overview", {
      query: period ? { periodId: period } : {},
    });
    if (version === loadVersion) overview.value = data;
    return true;
  } catch (error) {
    if (version === loadVersion) {
      loadFailed.value = true;
      notifyError(apiErrorMessage(error, "Strategjia nuk u ngarkua."));
    }
    return false;
  } finally {
    if (version === loadVersion) loading.value = false;
  }
}
watch(() => route.query.period, load);
onMounted(load);

const periodOptions = computed(() =>
  (overview.value?.periods || []).map((p) => ({
    value: p.id,
    label: `${p.label} · ${PERIOD_KINDS[p.kind]}`,
  })),
);
const objectives = computed(() => overview.value?.objectives || []);
const titleOf = (id: string | null) =>
  id ? objectives.value.find((o) => o.id === id)?.title || null : null;
const statusFilter = ref<"open" | "all">("open");
const visibleObjectives = computed(() =>
  objectives.value.filter(
    (o) =>
      statusFilter.value === "all" || ["draft", "active"].includes(o.status),
  ),
);
const pending = computed(() =>
  objectives.value.reduce(
    (n, o) => n + o.keyResults.reduce((s, k) => s + k.pending, 0),
    0,
  ),
);
// Everyone but the Director sees only what is assigned to them.
const isEmployee = computed(() => overview.value?.actor.role !== "owner");
const shortDate = formatDateSq;

// ---------------------------------------------------------------- modals
const companyOpen = ref(false);
const periodOpen = ref(false);
const objectiveOpen = ref(false);
const editingObjective = ref<ObjectiveView | null>(null);
const krOpen = ref(false);
const krObjective = ref<ObjectiveView | null>(null);
const editingKr = ref<KeyResultView | null>(null);
const measureOpen = ref(false);
const measuringKr = ref<KeyResultView | null>(null);
const historyOpen = ref(false);
const historyObjective = ref<ObjectiveView | null>(null);

// Show the confirmation only once the refreshed figures are on screen.
async function saved(message: string) {
  if (await load()) notifySuccess(message);
}
function openObjective(objective: ObjectiveView | null) {
  editingObjective.value = objective;
  objectiveOpen.value = true;
}
function openKr(objective: ObjectiveView, kr: KeyResultView | null) {
  krObjective.value = objective;
  editingKr.value = kr;
  krOpen.value = true;
}
function openMeasure(kr: KeyResultView) {
  measuringKr.value = kr;
  measureOpen.value = true;
}
function openHistory(objective: ObjectiveView) {
  historyObjective.value = objective;
  historyOpen.value = true;
}

// Status change / measurement rejection share one reason dialog.
const reason = reactive({
  open: false,
  title: "",
  description: "",
  confirmLabel: "",
  confirmColor: "primary" as "primary" | "error" | "success",
  required: false,
  submit: async (_: string) => {},
});
const dependency = reactive({
  open: false,
  title: "",
  initial: "",
  submit: async (_: string) => {},
});
function editDependencies(objective: {
  id: string;
  title: string;
  revision: number;
  dependencies?: string | null;
}) {
  Object.assign(dependency, {
    open: true,
    title: `Varësitë: ${objective.title}`,
    initial: objective.dependencies || "",
    submit: async (text: string) => {
      await $fetch(`/api/strategy/objectives/${objective.id}/dependencies`, {
        method: "PATCH",
        body: { text, revision: objective.revision },
      });
      await saved("Varësitë u ruajtën.");
    },
  });
}
function changeStatus(
  objective: ObjectiveView,
  status: "active" | "closed" | "cancelled",
) {
  const reopen = objective.status === "closed";
  Object.assign(reason, {
    open: true,
    title:
      status === "active"
        ? reopen
          ? "Rihap objektivin"
          : "Aprovo objektivin"
        : status === "closed"
          ? "Mbyll objektivin"
          : "Anulo objektivin",
    description:
      status === "active" && !reopen
        ? "Pas aprovimit, përgjegjësit mund të dorëzojnë matje dhe ndryshimet e KR kërkojnë arsye."
        : "Arsyeja ruhet në historinë e objektivit.",
    confirmLabel:
      status === "active"
        ? reopen
          ? "Rihap"
          : "Aprovo"
        : status === "closed"
          ? "Mbyll"
          : "Anulo objektivin",
    confirmColor:
      status === "cancelled"
        ? "error"
        : status === "active"
          ? "success"
          : "primary",
    required: status !== "active" || reopen,
    submit: async (text: string) => {
      await $fetch(`/api/strategy/objectives/${objective.id}/status`, {
        method: "PATCH",
        body: { status, reason: text, revision: objective.revision },
      });
      saved("Statusi i objektivit u përditësua.");
    },
  });
}
function rejectMeasurement(m: Measurement) {
  Object.assign(reason, {
    open: true,
    title: "Refuzo matjen",
    description:
      "Përgjegjësi njoftohet me arsyen dhe mund të dorëzojë matje të re.",
    confirmLabel: "Refuzo",
    confirmColor: "error",
    required: true,
    submit: async (text: string) => {
      await $fetch(`/api/strategy/measurements/${m.id}/review`, {
        method: "PATCH",
        body: { action: "reject", note: text, revision: m.revision },
      });
      saved("Matja u refuzua.");
    },
  });
}
const verifying = ref<string | null>(null);
async function verifyMeasurement(m: Measurement) {
  verifying.value = m.id;
  try {
    await $fetch(`/api/strategy/measurements/${m.id}/review`, {
      method: "PATCH",
      body: { action: "verify", revision: m.revision },
    });
    saved("Matja u verifikua dhe hyn në progres.");
  } catch (error) {
    notifyError(apiErrorMessage(error, "Verifikimi dështoi."));
  } finally {
    verifying.value = null;
  }
}
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Strategjia"
      :description="
        isEmployee
          ? 'Ku po shkon kompania dhe çfarë pritet nga ti.'
          : 'Ku duam të arrijmë dhe sa kemi arritur.'
      "
      icon="i-lucide-target"
    >
      <template v-if="overview?.canManage">
        <UButton
          variant="outline"
          icon="i-lucide-calendar-plus"
          label="Periudhë e re"
          @click="periodOpen = true"
        />
        <UButton
          icon="i-lucide-plus"
          label="Objektiv i ri"
          :disabled="!overview.period"
          @click="openObjective(null)"
        />
      </template>
    </HrPageHeader>

    <div
      v-if="loading"
      class="space-y-3"
      aria-busy="true"
      aria-label="Duke ngarkuar strategjinë"
    >
      <USkeleton class="h-24 w-full" />
      <USkeleton v-for="i in 2" :key="i" class="h-40 w-full" />
    </div>

    <UCard v-else-if="loadFailed && !overview" class="hr-card">
      <HrEmptyState
        icon="i-lucide-cloud-off"
        title="Strategjia nuk u ngarkua"
        description="Kontrollo lidhjen dhe provo përsëri."
      />
      <div class="flex justify-center pb-6">
        <UButton
          icon="i-lucide-refresh-cw"
          label="Provo përsëri"
          @click="load"
        />
      </div>
    </UCard>

    <template v-else-if="overview">
      <section
        v-if="!isEmployee"
        class="relative overflow-hidden rounded-2xl border border-default bg-gradient-to-br from-primary/10 via-default to-default"
        aria-label="Vizioni dhe misioni i kompanisë"
      >
        <UButton
          v-if="overview.canManage"
          class="absolute right-3 top-3 rounded-full"
          size="sm"
          color="neutral"
          variant="ghost"
          icon="i-lucide-pencil"
          label="Edito"
          @click="companyOpen = true"
        />
        <div
          class="grid divide-y divide-default md:grid-cols-2 md:divide-x md:divide-y-0"
        >
          <div
            v-for="item in [
              {
                label: 'Vizioni',
                hint: 'Ku duam të arrijmë',
                icon: 'i-lucide-telescope',
                text: overview.company?.vision,
              },
              {
                label: 'Misioni',
                hint: 'Si do të arrijmë atje',
                icon: 'i-lucide-rocket',
                text: overview.company?.mission,
              },
            ]"
            :key="item.label"
            class="flex gap-4 p-5 sm:p-6"
          >
            <span
              class="grid size-11 shrink-0 place-items-center rounded-xl bg-primary/15 text-primary"
            >
              <UIcon :name="item.icon" class="size-5" />
            </span>
            <div class="min-w-0">
              <h2 class="font-semibold text-highlighted">{{ item.label }}</h2>
              <p class="text-xs text-muted">{{ item.hint }}</p>
              <p
                class="mt-3 text-base leading-7"
                :class="item.text ? 'text-highlighted' : 'italic text-muted'"
              >
                {{ item.text || "Ende i papërcaktuar" }}
              </p>
            </div>
          </div>
        </div>
      </section>

      <UCard v-if="!overview.periods.length" class="hr-card">
        <HrEmptyState
          icon="i-lucide-calendar-range"
          title="Ende nuk ka periudhë strategjike"
          :description="
            overview.canManage
              ? 'Krijo periudhën e parë (p.sh. viti 2027), pastaj shto objektivat dhe Key Results.'
              : 'Drejtori nuk ka publikuar ende objektiva për ty.'
          "
        />
        <div v-if="overview.canManage" class="flex justify-center pb-6">
          <UButton
            icon="i-lucide-calendar-plus"
            label="Krijo periudhën e parë"
            @click="periodOpen = true"
          />
        </div>
      </UCard>

      <template v-else>
        <div class="flex flex-wrap items-center gap-3">
          <USelect
            v-model="periodId"
            :items="periodOptions"
            class="w-full sm:w-64"
            aria-label="Periudha"
          />
          <p v-if="overview.period" class="text-sm text-muted">
            deri {{ shortDate(overview.period.ends_on) }}
          </p>
          <UCheckbox
            v-if="!isEmployee"
            class="ml-auto"
            label="Shfaq edhe të mbyllurat"
            :model-value="statusFilter === 'all'"
            @update:model-value="(v) => (statusFilter = v ? 'all' : 'open')"
          />
        </div>

        <UAlert
          v-if="overview.canManage && pending"
          color="warning"
          variant="subtle"
          icon="i-lucide-hand"
          :title="
            pending === 1
              ? '1 vlerë e raportuar pret konfirmimin tënd'
              : `${pending} vlera të raportuara presin konfirmimin tënd`
          "
        />

        <StrategyMyResults
          v-if="isEmployee"
          :overview="overview"
          @measure="openMeasure"
        />
        <UCard v-else-if="!visibleObjectives.length" class="hr-card">
          <HrEmptyState
            icon="i-lucide-target"
            :title="
              objectives.length
                ? 'Nuk ka objektiva sipas filtrit'
                : 'Ende pa objektiva në këtë periudhë'
            "
            :description="
              overview.canManage
                ? 'Shto një objektiv dhe të paktën një rezultat të matshëm, pastaj aprovoje.'
                : 'Objektivat ku je përgjegjës do të shfaqen këtu pasi të aprovohen.'
            "
          />
        </UCard>
        <div v-else class="space-y-3">
          <StrategyObjectiveCard
            v-for="objective in visibleObjectives"
            :key="objective.id"
            :objective="objective"
            :overview="overview"
            :parent-title="titleOf(objective.parent_id)"
            @edit="openObjective(objective)"
            @status="(s) => changeStatus(objective, s)"
            @history="openHistory(objective)"
            @dependencies="editDependencies(objective)"
            @add-kr="openKr(objective, null)"
            @edit-kr="(kr) => openKr(objective, kr)"
            @measure="openMeasure"
            @verify="verifyMeasurement"
            @reject="rejectMeasurement"
          />
        </div>
      </template>

      <StrategyCompanyModal
        v-model:open="companyOpen"
        :company="overview.company"
        @saved="saved('Vizioni dhe misioni u ruajtën.')"
      />
      <StrategyPeriodModal
        v-model:open="periodOpen"
        :periods="overview.periods"
        @saved="
          (id) => {
            notifySuccess('Periudha u krijua.');
            periodId = id;
          }
        "
      />
      <StrategyObjectiveModal
        v-model:open="objectiveOpen"
        :overview="overview"
        :objective="editingObjective"
        @saved="saved('Objektivi u ruajt.')"
      />
      <StrategyKeyResultModal
        v-model:open="krOpen"
        :overview="overview"
        :objective="krObjective"
        :key-result="editingKr"
        @saved="saved('Key Result u ruajt.')"
      />
      <StrategyMeasurementModal
        v-model:open="measureOpen"
        :key-result="measuringKr"
        :today="overview.today"
        @saved="saved('Matja u dorëzua për verifikim.')"
      />
      <StrategyHistoryModal
        v-model:open="historyOpen"
        :objective-id="historyObjective?.id || null"
        :title="historyObjective?.title || ''"
      />
      <StrategyReasonModal
        v-model:open="dependency.open"
        :title="dependency.title"
        description="Çfarë duhet të ndodhë ose kush duhet të japë diçka që ky objektiv të arrihet."
        confirm-label="Ruaj"
        reason-label="Varet nga"
        :initial="dependency.initial"
        :submit="dependency.submit"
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
    </template>
  </section>
</template>
