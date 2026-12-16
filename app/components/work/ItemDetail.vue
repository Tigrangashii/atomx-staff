<script setup lang="ts">
import { formatDateSq, formatDateTimeSq } from "~~/shared/utils/okr";
import {
  allowedMoves,
  PRIORITIES,
  WORK_STATUSES,
  WORK_TYPES,
  type WorkRole,
  type WorkStatus,
} from "~~/shared/utils/work";
import type { WorkData, WorkItem } from "~/types/work";
import type { Attachment } from "./Attachments.vue";

const props = defineProps<{
  projectId: string;
  data: WorkData;
  item: WorkItem | null;
}>();
const emit = defineEmits<{ changed: [message: string]; edit: [] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";

type Activity = {
  attachments: Attachment[];
  comments: {
    id: string;
    author_name: string;
    body: string;
    created_at: string;
  }[];
  events: {
    id: string;
    action: string;
    actor_name: string;
    reason: string | null;
    created_at: string;
  }[];
};
const activity = ref<Activity | null>(null);
const busy = ref(false);
const errorMessage = ref("");
const comment = ref("");
const criterion = ref("");
const note = ref("");
const progress = reactive({
  actualHours: undefined as number | undefined,
  remainingHours: undefined as number | undefined,
  blockedReason: "",
  blockerOwnerId: NONE,
});
const base = computed(
  () => `/api/projects/${props.projectId}/work/${props.item?.id}`,
);
const role = computed<WorkRole>(() => {
  if (props.data.canManage) return "director";
  if (props.item?.reviewer_id === props.data.actorId) return "reviewer";
  if (props.item?.assignee_id === props.data.actorId) return "assignee";
  return "member";
});
const category = computed(() =>
  props.data.categories.find((c) => c.code === props.item?.category),
);
const moves = computed(() =>
  props.item
    ? allowedMoves(
        category.value?.workflow || [],
        {
          status: props.item.status,
          hasReviewer: Boolean(props.item.reviewer_id),
          blocked: Boolean(props.item.blocked_reason),
        },
        role.value,
      )
    : [],
);
const closed = computed(
  () => props.item?.status === "done" || props.item?.status === "cancelled",
);
const name = (id: string | null) => (id ? props.data.people[id] || "—" : "—");
const memberOptions = computed(() => [
  { value: NONE, label: "Askush" },
  ...props.data.members.map((m) => ({
    value: m.id,
    label: m.full_name || "Pa emër",
  })),
]);
const dependencyText = computed(() =>
  (props.item?.dependsOn || [])
    .map((id) => props.data.items.find((i) => i.id === id))
    .filter((i): i is WorkItem => Boolean(i))
    .map((d) => `#${d.number} (${WORK_STATUSES[d.status]})`)
    .join(", "),
);

async function loadActivity() {
  if (!props.item) return;
  try {
    activity.value = await $fetch<Activity>(`${base.value}/activity`);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Historia nuk u ngarkua.");
  }
}
function fillProgress() {
  const i = props.item;
  Object.assign(progress, {
    actualHours: i?.actual_hours ?? undefined,
    remainingHours: i?.remaining_hours ?? undefined,
    blockedReason: i?.blocked_reason || "",
    blockerOwnerId: i?.blocker_owner_id || NONE,
  });
}
watch(
  () => (open.value ? props.item?.id : null),
  (openId) => {
    if (!openId) return;
    errorMessage.value = "";
    note.value = "";
    comment.value = "";
    activity.value = null;
    fillProgress();
    loadActivity();
  },
  { immediate: true },
);
watch(() => props.item?.revision, fillProgress);

async function run(action: () => Promise<unknown>, done: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await action();
    emit("changed", done);
    await loadActivity();
    return true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Veprimi dështoi.");
    return false;
  } finally {
    busy.value = false;
  }
}
async function move(status: WorkStatus) {
  const ok = await run(
    () =>
      $fetch(`${base.value}/move`, {
        method: "PATCH",
        body: { status, note: note.value, revision: props.item!.revision },
      }),
    "Statusi u përditësua.",
  );
  if (ok) note.value = "";
}
const num = (v: unknown) =>
  v === null || v === "" || v === undefined ? null : Number(v);
const saveProgress = () =>
  run(
    () =>
      $fetch(`${base.value}/progress`, {
        method: "PATCH",
        body: {
          actualHours: num(progress.actualHours),
          remainingHours: num(progress.remainingHours),
          blockedReason: progress.blockedReason,
          blockerOwnerId:
            progress.blockerOwnerId === NONE ? null : progress.blockerOwnerId,
          revision: props.item!.revision,
        },
      }),
    "Përparimi u ruajt.",
  );
const setMet = (id: string, met: boolean) =>
  run(
    () =>
      $fetch(`${base.value}/criteria/${id}`, {
        method: "PATCH",
        body: { met },
      }),
    "Kriteri u përditësua.",
  );
async function addCriterion() {
  const ok = await run(
    () =>
      $fetch(`${base.value}/criteria`, {
        method: "POST",
        body: { title: criterion.value },
      }),
    "Kriteri u shtua.",
  );
  if (ok) criterion.value = "";
}
async function addComment() {
  if (!comment.value.trim()) return;
  const ok = await run(
    () =>
      $fetch(`${base.value}/comments`, {
        method: "POST",
        body: { body: comment.value },
      }),
    "Komenti u shtua.",
  );
  if (ok) comment.value = "";
}
const moveLabel = (m: { status: WorkStatus; direction: string }) =>
  m.direction === "cancel"
    ? "Anulo detyrën"
    : m.direction === "back"
      ? `Kthe te: ${WORK_STATUSES[m.status]}`
      : `Kalo te: ${WORK_STATUSES[m.status]}`;
const moveColor = (direction: string) =>
  direction === "cancel"
    ? ("error" as const)
    : direction === "back"
      ? ("neutral" as const)
      : ("primary" as const);
const repeatOptions = [
  { value: "none", label: "Nuk përsëritet" },
  { value: "day", label: "Çdo ditë" },
  { value: "week", label: "Çdo javë" },
  { value: "month", label: "Çdo muaj" },
];
const repeatLabel = (value: string | null) =>
  repeatOptions.find((o) => o.value === (value || "none"))!.label;
const setRepeat = (repeat: string) =>
  run(
    () =>
      $fetch(`${base.value}/repeat`, {
        method: "PATCH",
        body: { repeat, revision: props.item!.revision },
      }),
    "Përsëritja u ruajt.",
  );
const saveAsTemplate = () =>
  run(
    () => $fetch(`${base.value}/template`, { method: "POST" }),
    "U ruajt si shabllon.",
  );
async function filesChanged(message: string) {
  emit("changed", message);
  await loadActivity();
}
const actionLabels: Record<string, string> = {
  created: "krijoi detyrën",
  updated: "ndryshoi detyrën",
  blocked: "e shënoi si të bllokuar",
  unblocked: "hoqi bllokimin",
  progress: "përditësoi përparimin",
  criterion_added: "shtoi kriter",
  criterion_met: "plotësoi kriter",
  criterion_unmet: "rihapi kriter",
  attachment_added: "ngarkoi skedar",
  attachment_removed: "fshiu skedar",
  repeat_changed: "ndryshoi përsëritjen",
};
const eventText = (action: string) =>
  action.startsWith("status_")
    ? `e kaloi te ${WORK_STATUSES[action.slice(7) as WorkStatus] || action}`
    : actionLabels[action] || action;
const subtitle = computed(() =>
  props.item
    ? `${WORK_TYPES[props.item.item_type]} · ${category.value?.label} · ${PRIORITIES[props.item.priority]}`
    : undefined,
);
</script>

<template>
  <UModal
    v-model:open="open"
    :title="item ? `#${item.number} ${item.title}` : 'Detyra'"
    :description="subtitle"
    :ui="{ content: 'sm:max-w-3xl' }"
  >
    <template #body>
      <div v-if="item" class="space-y-5 text-sm">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <div class="flex flex-wrap items-center gap-2">
          <UBadge variant="subtle">{{ WORK_STATUSES[item.status] }}</UBadge>
          <UBadge v-if="item.blocked_reason" color="error" variant="subtle"
            >E bllokuar</UBadge
          >
          <UButton
            v-if="data.canManage"
            class="ml-auto"
            size="xs"
            color="neutral"
            variant="outline"
            icon="i-lucide-copy"
            label="Ruaj si shabllon"
            :disabled="busy"
            @click="saveAsTemplate"
          />
          <UButton
            v-if="data.canAssign"
            :class="{ 'ml-auto': !data.canManage }"
            size="xs"
            variant="outline"
            icon="i-lucide-pencil"
            label="Edito"
            @click="emit('edit')"
          />
        </div>
        <p v-if="item.description" class="whitespace-pre-wrap">
          {{ item.description }}
        </p>
        <dl class="grid grid-cols-2 gap-3 sm:grid-cols-4">
          <div>
            <dt class="text-xs text-muted">Përgjegjësi</dt>
            <dd>{{ name(item.assignee_id) }}</dd>
          </div>
          <div>
            <dt class="text-xs text-muted">Shqyrtuesi</dt>
            <dd>{{ name(item.reviewer_id) }}</dd>
          </div>
          <div>
            <dt class="text-xs text-muted">Afati</dt>
            <dd>{{ formatDateSq(item.due_date) }}</dd>
          </div>
          <div>
            <dt class="text-xs text-muted">Orët e vlerësuara</dt>
            <dd>{{ item.estimated_hours ?? "—" }}</dd>
          </div>
        </dl>
        <div
          v-if="item.item_type === 'task' && !closed"
          class="flex flex-wrap items-center gap-2"
        >
          <UIcon name="i-lucide-repeat" class="size-4 text-muted" />
          <USelect
            v-if="data.canManage"
            :model-value="item.repeat_every || 'none'"
            :items="repeatOptions"
            size="sm"
            class="w-44"
            aria-label="Përsëritja"
            :disabled="busy"
            @update:model-value="(v) => setRepeat(String(v))"
          />
          <span v-else>{{ repeatLabel(item.repeat_every) }}</span>
          <span v-if="item.repeat_every" class="text-xs text-muted"
            >Kur përfundon, krijohet detyra e radhës.</span
          >
        </div>
        <p v-if="dependencyText" class="text-muted">
          Varet nga: {{ dependencyText }}
        </p>
        <p v-if="item.evidence_note" class="text-success">
          Evidenca: {{ item.evidence_note }}
        </p>

        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Kriteret e pranimit</h3>
          <p v-if="!item.criteria.length" class="text-muted">Pa kritere.</p>
          <UCheckbox
            v-for="c in item.criteria"
            :key="c.id"
            :model-value="c.met"
            :label="c.title"
            :disabled="busy || closed || role === 'member'"
            @update:model-value="(v) => setMet(c.id, v === true)"
          />
          <div v-if="data.canManage && !closed" class="flex gap-2">
            <UInput
              v-model="criterion"
              class="flex-1"
              :maxlength="300"
              placeholder="Kriter i ri i detyrueshëm"
            />
            <UButton
              variant="outline"
              label="Shto kriter"
              :disabled="criterion.trim().length < 2 || busy"
              @click="addCriterion"
            />
          </div>
        </section>

        <WorkAttachments
          :base="base"
          :files="activity?.attachments ?? null"
          :actor-id="data.actorId"
          :can-manage="data.canManage"
          @changed="filesChanged"
        />

        <section v-if="moves.length" class="space-y-2">
          <h3 class="font-semibold text-highlighted">Lëviz detyrën</h3>
          <UTextarea
            v-model="note"
            :rows="2"
            class="w-full"
            :maxlength="2000"
            placeholder="Evidenca (kur përfundon) ose arsyeja (kur kthehet ose anulohet)"
          />
          <div class="flex flex-wrap gap-2">
            <UButton
              v-for="m in moves"
              :key="m.status"
              size="sm"
              :variant="m.direction === 'forward' ? 'solid' : 'outline'"
              :color="moveColor(m.direction)"
              :label="moveLabel(m)"
              :disabled="busy"
              @click="move(m.status)"
            />
          </div>
        </section>

        <section v-if="role !== 'member'" class="space-y-2">
          <h3 class="font-semibold text-highlighted">Përparimi</h3>
          <div class="grid gap-3 sm:grid-cols-2">
            <UFormField label="Orët reale">
              <UInput
                v-model.number="progress.actualHours"
                type="number"
                min="0"
                step="0.25"
                class="w-full"
              />
            </UFormField>
            <UFormField label="Orët e mbetura">
              <UInput
                v-model.number="progress.remainingHours"
                type="number"
                min="0"
                step="0.25"
                class="w-full"
              />
            </UFormField>
            <UFormField label="Pse është e bllokuar?" hint="Bosh = jo">
              <UInput
                v-model="progress.blockedReason"
                class="w-full"
                :maxlength="1000"
                :disabled="closed"
              />
            </UFormField>
            <UFormField label="Kush e zgjidh bllokimin?">
              <USelect
                v-model="progress.blockerOwnerId"
                :items="memberOptions"
                class="w-full"
                :disabled="closed"
              />
            </UFormField>
          </div>
          <UButton
            size="sm"
            variant="outline"
            label="Ruaj përparimin"
            :loading="busy"
            @click="saveProgress"
          />
        </section>

        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Komentet</h3>
          <USkeleton v-if="!activity" class="h-10 w-full" />
          <template v-else>
            <div v-for="c in activity.comments" :key="c.id">
              <p class="text-xs text-muted">
                {{ c.author_name }} · {{ formatDateTimeSq(c.created_at) }}
              </p>
              <p class="whitespace-pre-wrap">{{ c.body }}</p>
            </div>
          </template>
          <div class="flex gap-2">
            <UInput
              v-model="comment"
              class="flex-1"
              :maxlength="4000"
              placeholder="Shkruaj koment"
              @keydown.enter.prevent="addComment"
            />
            <UButton
              variant="outline"
              label="Dërgo"
              :disabled="!comment.trim() || busy"
              @click="addComment"
            />
          </div>
        </section>

        <details v-if="activity?.events.length">
          <summary class="cursor-pointer text-muted">
            Historia ({{ activity.events.length }})
          </summary>
          <ul class="mt-2 space-y-1 text-xs">
            <li v-for="e in activity.events" :key="e.id">
              {{ formatDateTimeSq(e.created_at) }} — {{ e.actor_name }}
              {{ eventText(e.action) }}
              <span v-if="e.reason" class="text-muted">: {{ e.reason }}</span>
            </li>
          </ul>
        </details>
      </div>
    </template>
  </UModal>
</template>
