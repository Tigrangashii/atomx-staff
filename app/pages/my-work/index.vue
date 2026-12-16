<script setup lang="ts">
import { isWorkOverdue } from "~~/shared/utils/work";
import {
  planTasks,
  reportDraft,
  type ReportDraft,
  type WorkspaceTask,
} from "~~/shared/utils/workspace";

definePageMeta({ middleware: ["auth"] });

type Task = WorkspaceTask & {
  assignee_id: string | null;
  reviewer_id: string | null;
  blocker_owner_id: string | null;
};
type Data = {
  actorId: string;
  today: string;
  tasks: Task[];
  touched: Task[];
  projects: { id: string; name: string }[];
  myProjects: { id: string; name: string }[];
  milestones: {
    id: string;
    project_id: string;
    title: string;
    planned_date: string;
  }[];
  goals: {
    id: string;
    title: string;
    objective: string;
    progress: number | null;
  }[];
  week: {
    availableHours: number | null;
    plannedHours: number;
    leaveDays: number;
    unestimated: number;
    undated: number;
  };
  attendance: { check_in: string | null; check_out: string | null } | null;
  notifications: {
    id: string;
    title: string;
    message: string;
    created_at: string;
  }[];
};

const data = ref<Data | null>(null);
const loading = ref(true);
const errorMessage = ref("");
useFeedbackToast(null, errorMessage);

async function load() {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/workspace")) as unknown as Data;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Hapësira nuk u ngarkua.");
  } finally {
    loading.value = false;
  }
}
onMounted(load);

const mine = computed(() =>
  (data.value?.tasks || []).filter(
    (t) => t.assignee_id === data.value!.actorId,
  ),
);
const plan = computed(() => planTasks(mine.value, data.value?.today || ""));
const REVIEW = ["code_review", "review", "approval"];
const reviews = computed(() =>
  (data.value?.tasks || []).filter(
    (t) => t.reviewer_id === data.value!.actorId && REVIEW.includes(t.status),
  ),
);
const blockers = computed(() =>
  (data.value?.tasks || []).filter(
    (t) => t.blocker_owner_id === data.value!.actorId && t.blocked_reason,
  ),
);
const waiting = computed(() => reviews.value.length + blockers.value.length);
const overdue = computed(
  () =>
    mine.value.filter((t) => isWorkOverdue(t, data.value?.today || "")).length,
);

const count = (n: number, one: string, many: string) =>
  `${n} ${n === 1 ? one : many}`;
const summary = computed(() => {
  if (!data.value) return "Detyrat e tua dhe gjërat që presin veprimin tënd.";
  const parts = [];
  if (plan.value.today.length)
    parts.push(count(plan.value.today.length, "detyrë", "detyra") + " për sot");
  if (waiting.value)
    parts.push(
      count(waiting.value, "gjë pret", "gjëra presin") + " veprimin tënd",
    );
  return parts.length
    ? `Ke ${parts.join(" dhe ")}.`
    : "Nuk ke asgjë urgjente sot.";
});

// Work the hours figure cannot include, so it is not read as the whole story.
const notCounted = computed(() => {
  const w = data.value?.week;
  if (!w) return "";
  const parts = [];
  if (w.unestimated)
    parts.push(count(w.unestimated, "detyrë", "detyra") + " pa orë");
  if (w.undated) parts.push(count(w.undated, "detyrë", "detyra") + " pa afat");
  return parts.join(", ");
});

const weekShare = computed(() => {
  const w = data.value?.week;
  if (!w || !w.availableHours) return null;
  return Math.round((w.plannedHours / w.availableHours) * 100);
});

const projectName = (id: string) =>
  data.value?.projects.find((p) => p.id === id)?.name || "—";

// One report per project: offer the projects the person actually worked on.
const reportProjects = computed(() =>
  [...new Set((data.value?.touched || []).map((t) => t.project_id))].map(
    (id) => ({ id, name: projectName(id) }),
  ),
);
// Handed to /reports through app state, never through the URL.
const draft = useState<ReportDraft | null>("atomx-report-draft", () => null);
function prepareReport(projectId: string) {
  const d = data.value!;
  draft.value = reportDraft({
    projectId,
    projectName: projectName(projectId),
    today: d.today,
    touched: d.touched,
    open: mine.value,
  });
  navigateTo("/reports");
}
// With work in several projects the person picks which report to prepare.
const reportItems = computed(() =>
  reportProjects.value.map((p) => ({
    label: p.name,
    onSelect: () => prepareReport(p.id),
  })),
);
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Hapësira ime"
      :description="summary"
      icon="i-lucide-list-checks"
    >
      <UDropdownMenu v-if="reportItems.length > 1" :items="reportItems">
        <UButton
          icon="i-lucide-file-pen"
          trailing-icon="i-lucide-chevron-down"
          label="Plotëso raportin ditor"
        />
      </UDropdownMenu>
      <UButton
        v-else
        icon="i-lucide-file-pen"
        label="Plotëso raportin ditor"
        @click="
          reportProjects[0]
            ? prepareReport(reportProjects[0].id)
            : navigateTo('/reports')
        "
      />
    </HrPageHeader>

    <div v-if="loading" class="grid gap-4 lg:grid-cols-3" aria-busy="true">
      <USkeleton class="h-80 lg:col-span-2" />
      <USkeleton class="h-80" />
    </div>
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>

    <template v-else>
      <dl class="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div class="rounded-xl border border-default bg-default p-4">
          <dt class="flex items-center gap-2 text-xs text-muted">
            <UIcon name="i-lucide-sun" class="size-4 text-primary" /> Për sot
          </dt>
          <dd class="mt-2 text-2xl font-semibold text-highlighted">
            {{ plan.today.length }}
          </dd>
        </div>
        <div class="rounded-xl border border-default bg-default p-4">
          <dt class="flex items-center gap-2 text-xs text-muted">
            <UIcon
              name="i-lucide-alarm-clock"
              class="size-4"
              :class="overdue ? 'text-error' : 'text-primary'"
            />
            Me vonesë
          </dt>
          <dd
            class="mt-2 text-2xl font-semibold"
            :class="overdue ? 'text-error' : 'text-highlighted'"
          >
            {{ overdue }}
          </dd>
        </div>
        <div class="rounded-xl border border-default bg-default p-4">
          <dt class="flex items-center gap-2 text-xs text-muted">
            <UIcon
              name="i-lucide-hand"
              class="size-4"
              :class="waiting ? 'text-warning' : 'text-primary'"
            />
            Presin ty
          </dt>
          <dd
            class="mt-2 text-2xl font-semibold"
            :class="waiting ? 'text-warning' : 'text-highlighted'"
          >
            {{ waiting }}
          </dd>
        </div>
        <div class="rounded-xl border border-default bg-default p-4">
          <dt class="flex items-center gap-2 text-xs text-muted">
            <UIcon name="i-lucide-gauge" class="size-4 text-primary" /> Orët
            këtë javë
          </dt>
          <dd class="mt-2">
            <span class="text-2xl font-semibold text-highlighted"
              >{{ data.week.plannedHours }}h</span
            >
            <span
              v-if="data.week.availableHours !== null"
              class="text-sm text-muted"
            >
              nga {{ data.week.availableHours }}h
            </span>
            <div
              v-if="weekShare !== null"
              class="mt-2 h-1.5 overflow-hidden rounded-full bg-elevated"
              aria-hidden="true"
            >
              <div
                class="h-full rounded-full"
                :class="weekShare > 100 ? 'bg-error' : 'bg-primary'"
                :style="{ width: `${Math.min(weekShare, 100)}%` }"
              />
            </div>
            <span v-else class="block text-xs text-muted"
              >Orari ende pa u regjistruar</span
            >
            <p v-if="notCounted" class="mt-2 text-xs text-warning">
              Pa llogaritur: {{ notCounted }}
            </p>
          </dd>
        </div>
      </dl>

      <div class="space-y-4">
        <div class="space-y-4">
          <section
            v-if="waiting"
            class="overflow-hidden rounded-xl border border-warning/40 bg-default"
            aria-labelledby="waiting-title"
          >
            <h2
              id="waiting-title"
              class="flex items-center gap-2 border-b border-default bg-warning/10 px-4 py-3 text-sm font-semibold text-highlighted sm:px-5"
            >
              <UIcon name="i-lucide-hand" class="size-4 text-warning" />
              Presin veprimin tënd
            </h2>
            <WorkspaceTaskList
              v-if="reviews.length"
              :tasks="reviews"
              :today="data.today"
              :projects="data.projects"
              action="Shqyrto"
            />
            <WorkspaceTaskList
              v-if="blockers.length"
              class="border-t border-default"
              :tasks="blockers"
              :today="data.today"
              :projects="data.projects"
              action="Zhblloko"
            />
          </section>
        </div>

        <WorkspaceMeetings />

        <WorkBoard @changed="load" />
      </div>
    </template>
  </section>
</template>
