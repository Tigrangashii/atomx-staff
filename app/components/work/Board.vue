<script setup lang="ts">
import { formatDateSq } from "~~/shared/utils/okr";
import {
  allowedMoves,
  BOARD_COLUMNS,
  isWorkOverdue,
  PRIORITIES,
  sortWork,
  WORK_STATUSES,
  WORKFLOW,
  type Priority,
  type WorkRole,
  type WorkStatus,
} from "~~/shared/utils/work";
import type { WorkData, WorkItem } from "~/types/work";

/**
 * Kanban. With a projectId it shows one project; without it, the tasks of
 * every project the person belongs to.
 */
const props = defineProps<{ projectId?: string }>();
const emit = defineEmits<{ changed: [] }>();

type Card = {
  id: string;
  number: number;
  project_id: string;
  priority: Priority;
  title: string;
  status: WorkStatus;
  assignee_id: string | null;
  reviewer_id: string | null;
  due_date: string | null;
  blocked_reason: string | null;
  revision: number;
};
type Board = {
  actorId: string;
  canManage: boolean;
  canAssign?: boolean;
  today: string;
  items: Card[];
  people: Record<string, string>;
  projects: { id: string; name: string }[];
};

const route = useRoute();
const board = ref<Board | null>(null);
const failed = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);

const ALL = "__all";
const MINE = "__mine";
const search = ref("");
const person = ref(props.projectId ? ALL : MINE);
const project = ref(ALL);

// Full data of one project, needed by the detail and edit windows.
const detail = ref<WorkData | null>(null);
const detailProject = ref("");
const selectedId = ref<string | null>(null);
const detailOpen = ref(false);
const formOpen = ref(false);
const bulkOpen = ref(false);
const templatesOpen = ref(false);
const editing = ref<WorkItem | null>(null);
const selected = computed(
  () => detail.value?.items.find((i) => i.id === selectedId.value) || null,
);

const fetchProject = async (id: string) =>
  (await $fetch(`/api/projects/${id}/work`)) as unknown as WorkData;

async function load() {
  failed.value = false;
  try {
    if (props.projectId) {
      const data = await fetchProject(props.projectId);
      detail.value = data;
      detailProject.value = props.projectId;
      board.value = {
        ...data,
        items: data.items.filter((i) => i.status !== "cancelled"),
        projects: [],
      };
    } else {
      board.value = (await $fetch("/api/work/board")) as unknown as Board;
    }
  } catch (error) {
    failed.value = true;
    errorMessage.value = apiErrorMessage(error, "Detyrat nuk u ngarkuan.");
  }
}
onMounted(async () => {
  await load();
  // Deep link from "Hapësira ime".
  const id = route.query.task;
  const card = board.value?.items.find((i) => i.id === id);
  if (props.projectId && card) show(card);
});

watch(
  () => route.query.task,
  (id) => {
    const card = board.value?.items.find((i) => i.id === id);
    if (props.projectId && card) show(card);
  },
);

async function show(card: { id: string; project_id: string }) {
  errorMessage.value = "";
  try {
    if (!props.projectId) {
      detail.value = await fetchProject(card.project_id);
      detailProject.value = card.project_id;
    }
    selectedId.value = card.id;
    detailOpen.value = true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Detyra nuk u hap.");
  }
}
function openForm(item: WorkItem | null) {
  editing.value = item;
  if (item) detailOpen.value = false;
  formOpen.value = true;
}
async function changed(message: string) {
  errorMessage.value = "";
  successMessage.value = "";
  await load();
  if (!props.projectId && detailProject.value)
    detail.value = await fetchProject(detailProject.value).catch(
      () => detail.value,
    );
  if (!failed.value) successMessage.value = message;
  emit("changed");
}

const personOptions = computed(() => {
  const people = Object.entries(board.value?.people || {}).filter(
    ([id]) => id !== board.value?.actorId,
  );
  return [
    { value: MINE, label: "Detyrat e mia" },
    { value: ALL, label: "Gjithë ekipi" },
    ...people.map(([value, label]) => ({ value, label })),
  ];
});
const projectOptions = computed(() => [
  { value: ALL, label: "Të gjitha projektet" },
  ...(board.value?.projects || []).map((p) => ({
    value: p.id,
    label: p.name,
  })),
]);
const projectName = (id: string) =>
  board.value?.projects.find((p) => p.id === id)?.name;

const filtered = computed(() => {
  const b = board.value;
  if (!b) return [];
  const q = search.value.trim().toLocaleLowerCase("sq-AL");
  return b.items.filter(
    (i) =>
      (person.value === ALL ||
        i.assignee_id === (person.value === MINE ? b.actorId : person.value)) &&
      (project.value === ALL || i.project_id === project.value) &&
      (!q || `#${i.number} ${i.title}`.toLocaleLowerCase("sq-AL").includes(q)),
  );
});
const columns = computed(() =>
  BOARD_COLUMNS.map((column) => ({
    ...column,
    items: sortWork(
      filtered.value.filter((i) =>
        (column.statuses as readonly string[]).includes(i.status),
      ),
      board.value?.today || "",
    ),
  })),
);

// ---------------------------------------------------------------- moving
function roleOn(card: Card): WorkRole {
  if (board.value?.canManage) return "director";
  if (card.reviewer_id === board.value?.actorId) return "reviewer";
  if (card.assignee_id === board.value?.actorId) return "assignee";
  return "member";
}
const dragged = ref<Card | null>(null);
const over = ref<string | null>(null);
const reason = reactive({
  open: false,
  title: "",
  description: "",
  label: "Arsyeja",
  submit: async (_: string) => {},
});

async function send(card: Card, status: WorkStatus, note: string) {
  await $fetch(`/api/projects/${card.project_id}/work/${card.id}/move`, {
    method: "PATCH",
    body: { status, note, revision: card.revision },
  });
  await changed(`"${card.title}" kaloi te ${WORK_STATUSES[status]}.`);
}

function why(card: Card, target: WorkStatus): string {
  const role = roleOn(card);
  if (role === "member")
    return "Vetëm përgjegjësi, shqyrtuesi ose Drejtori mund ta lëvizin këtë detyrë.";
  const from = WORKFLOW.indexOf(card.status);
  const to = WORKFLOW.indexOf(target);
  if (to > from + 1)
    return "Kalo hap pas hapi: Backlog → In Progress → In Review → Done.";
  if (to > from && card.blocked_reason)
    return "Detyra është e bllokuar. Hape dhe hiqe bllokimin së pari.";
  return "Këtë hap e aprovon shqyrtuesi ose Drejtori.";
}

async function drop(target: WorkStatus) {
  const card = dragged.value;
  dragged.value = null;
  over.value = null;
  if (!card || card.status === target) return;
  errorMessage.value = "";
  const move = allowedMoves(
    WORKFLOW,
    {
      status: card.status,
      hasReviewer: Boolean(card.reviewer_id),
      blocked: Boolean(card.blocked_reason),
    },
    roleOn(card),
  ).find((m) => m.status === target);
  // A step back is offered one at a time; the database allows any earlier one.
  const back =
    roleOn(card) !== "member" &&
    WORKFLOW.indexOf(target) < WORKFLOW.indexOf(card.status);
  if (!move && !back) {
    errorMessage.value = why(card, target);
    return;
  }
  if (target === "done" || back) {
    Object.assign(reason, {
      open: true,
      title: back
        ? `Kthe te ${WORK_STATUSES[target]}`
        : `Përfundo: ${card.title}`,
      description: back
        ? "Shkruaj pse po kthehet mbrapa."
        : "Shkruaj shkurt si e dëshmon që është kryer.",
      label: back ? "Arsyeja" : "Evidenca",
      submit: (note: string) => send(card, target, note),
    });
    return;
  }
  try {
    await send(card, target, "");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Detyra nuk u lëviz.");
  }
}

const priorityColor = {
  low: "neutral",
  medium: "neutral",
  high: "warning",
  urgent: "error",
} as const;
const initials = (id: string | null) =>
  (id && board.value?.people[id]?.slice(0, 1).toUpperCase()) || "?";
</script>

<template>
  <UCard class="hr-card">
    <template #header>
      <div class="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 class="font-semibold text-highlighted">
            {{ projectId ? "Detyrat" : "Detyrat e mia" }}
          </h2>
          <p class="text-xs text-muted">
            Kliko shigjetën për detaje. Tërhiqe kartën për ta kaluar në status
            tjetër.
          </p>
        </div>
        <div class="flex flex-wrap gap-2">
          <UInput
            v-model="search"
            icon="i-lucide-search"
            size="sm"
            placeholder="Kërko"
            aria-label="Kërko detyrë"
          />
          <USelect
            v-if="!projectId"
            v-model="project"
            :items="projectOptions"
            size="sm"
            class="w-48"
            aria-label="Projekti"
          />
          <USelect
            v-model="person"
            :items="personOptions"
            size="sm"
            class="w-40"
            aria-label="Përgjegjësi"
          />
          <UButton
            v-if="projectId && board?.canAssign"
            size="sm"
            color="neutral"
            variant="outline"
            icon="i-lucide-users"
            label="Cakto në grup"
            @click="bulkOpen = true"
          />
          <UButton
            v-if="projectId && board?.canManage"
            size="sm"
            color="neutral"
            variant="outline"
            icon="i-lucide-copy-plus"
            label="Nga shablloni"
            @click="templatesOpen = true"
          />
          <UButton
            v-if="projectId && board?.canAssign"
            size="sm"
            icon="i-lucide-plus"
            label="Detyrë e re"
            @click="openForm(null)"
          />
        </div>
      </div>
    </template>

    <div v-if="failed" class="space-y-2 text-sm">
      <p class="text-muted">Detyrat nuk u ngarkuan.</p>
      <UButton
        size="sm"
        variant="outline"
        label="Provo përsëri"
        @click="load"
      />
    </div>
    <USkeleton v-else-if="!board" class="h-64 w-full" />
    <div
      v-else
      class="grid auto-cols-[minmax(11rem,1fr)] grid-flow-col gap-3 overflow-x-auto pb-2"
    >
      <section
        v-for="column in columns"
        :key="column.key"
        class="flex min-h-48 flex-col rounded-lg border border-transparent bg-elevated/50 p-2 transition-colors"
        :class="{ 'border-primary! bg-primary/10': over === column.key }"
        :aria-label="column.label"
        @dragover.prevent="over = column.key"
        @dragleave.self="over = null"
        @drop.prevent="drop(column.key)"
      >
        <h3 class="mb-2 flex justify-between px-1 text-xs font-semibold">
          <span>{{ column.label }}</span>
          <span class="text-muted">{{ column.items.length }}</span>
        </h3>
        <ul class="flex-1 space-y-2">
          <li v-for="i in column.items" :key="i.id">
            <div
              class="w-full cursor-grab space-y-2 rounded-md border border-default bg-default p-3 text-left text-sm hover:border-primary active:cursor-grabbing"
              :class="{ 'opacity-50': dragged?.id === i.id }"
              draggable="true"
              @dragstart="
                dragged = i;
                $event.dataTransfer?.setData('text/plain', i.id);
              "
              @dragend="
                dragged = null;
                over = null;
              "
            >
              <div class="flex items-start justify-between gap-2">
                <p class="min-w-0 font-medium leading-snug text-highlighted">
                  {{ i.title }}
                </p>
                <UButton
                  class="-mr-1.5 -mt-1.5 shrink-0"
                  size="xs"
                  color="neutral"
                  variant="ghost"
                  icon="i-lucide-arrow-up-right"
                  :aria-label="`Hap detajet: ${i.title}`"
                  title="Hap detajet"
                  draggable="false"
                  @click="show(i)"
                />
              </div>
              <p v-if="!projectId" class="truncate text-xs text-muted">
                {{ projectName(i.project_id) }}
              </p>
              <div class="flex flex-wrap gap-1">
                <UBadge
                  size="sm"
                  variant="subtle"
                  :color="priorityColor[i.priority]"
                  >{{ PRIORITIES[i.priority] }}</UBadge
                >
                <UBadge
                  v-if="i.blocked_reason"
                  size="sm"
                  color="error"
                  variant="subtle"
                  >E bllokuar</UBadge
                >
              </div>
              <div class="flex items-center justify-between gap-2 text-xs">
                <span class="text-muted">#{{ i.number }}</span>
                <span class="flex items-center gap-2">
                  <span
                    v-if="i.due_date"
                    :class="
                      isWorkOverdue(i, board.today)
                        ? 'font-medium text-error'
                        : 'text-muted'
                    "
                  >
                    {{ formatDateSq(i.due_date).replace(/ \d{4}$/, "") }}
                  </span>
                  <span
                    class="grid size-6 place-items-center rounded-full text-[11px] font-semibold"
                    :class="
                      i.assignee_id
                        ? 'bg-primary/15 text-primary'
                        : 'border border-dashed border-accented text-dimmed'
                    "
                    :title="
                      i.assignee_id
                        ? board.people[i.assignee_id]
                        : 'Pa përgjegjës'
                    "
                  >
                    {{ initials(i.assignee_id) }}
                  </span>
                </span>
              </div>
            </div>
          </li>
        </ul>
        <p
          v-if="!column.items.length"
          class="py-4 text-center text-xs text-dimmed"
        >
          Asnjë detyrë
        </p>
      </section>
    </div>

    <template v-if="detail">
      <WorkItemDetail
        v-model:open="detailOpen"
        :project-id="detailProject"
        :data="detail"
        :item="selected"
        @changed="changed"
        @edit="openForm(selected)"
      />
      <WorkBulkAssign
        v-if="projectId && board?.canAssign"
        v-model:open="bulkOpen"
        :project-id="detailProject"
        :data="detail"
        @saved="changed"
      />
      <WorkTemplates
        v-if="projectId && board?.canManage"
        v-model:open="templatesOpen"
        :project-id="projectId"
        @created="changed"
      />
      <WorkItemForm
        v-model:open="formOpen"
        :project-id="detailProject"
        :data="detail"
        :item="editing"
        @saved="changed('Detyra u ruajt.')"
      />
    </template>
    <StrategyReasonModal
      v-model:open="reason.open"
      :title="reason.title"
      :description="reason.description"
      confirm-label="Ruaj"
      confirm-color="primary"
      :reason-required="true"
      :reason-label="reason.label"
      :submit="reason.submit"
    />
  </UCard>
</template>
