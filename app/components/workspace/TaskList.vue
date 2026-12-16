<script setup lang="ts">
import { formatDateSq } from "~~/shared/utils/okr";
import { daysBetween } from "~~/shared/utils/roadmap";
import { WORK_STATUSES, type Priority } from "~~/shared/utils/work";
import type { WorkspaceTask } from "~~/shared/utils/workspace";

const props = defineProps<{
  tasks: WorkspaceTask[];
  today: string;
  projects: { id: string; name: string }[];
  /** Button text when the row asks the reader to do something specific. */
  action?: string;
}>();

const projectName = (id: string) =>
  props.projects.find((p) => p.id === id)?.name || "—";

const priorityDot: Record<Priority, string> = {
  urgent: "bg-error",
  high: "bg-warning",
  medium: "bg-primary",
  low: "bg-accented",
};
const priorityName: Record<Priority, string> = {
  urgent: "Urgjente",
  high: "Prioritet i lartë",
  medium: "Prioritet mesatar",
  low: "Prioritet i ulët",
};

/** "Sot", "Nesër" or "2 ditë vonesë" reads faster than a date. */
function due(date: string | null) {
  if (!date) return { text: "Pa afat", tone: "text-dimmed" };
  const days = daysBetween(props.today, date);
  if (days < 0)
    return {
      text: days === -1 ? "1 ditë vonesë" : `${-days} ditë vonesë`,
      tone: "font-medium text-error",
    };
  if (days === 0) return { text: "Sot", tone: "font-medium text-warning" };
  if (days === 1) return { text: "Nesër", tone: "text-default" };
  return {
    text: formatDateSq(date).replace(/ \d{4}$/, ""),
    tone: "text-muted",
  };
}
</script>

<template>
  <ul class="divide-y divide-default">
    <li v-for="t in tasks" :key="t.id">
      <NuxtLink
        :to="{ path: `/projects/${t.project_id}`, query: { task: t.id } }"
        class="group flex items-center gap-3 px-4 py-3 transition-colors hover:bg-elevated/60 focus-visible:bg-elevated sm:px-5"
      >
        <span
          class="size-2.5 shrink-0 rounded-full"
          :class="priorityDot[t.priority]"
          :title="priorityName[t.priority]"
          role="img"
          :aria-label="priorityName[t.priority]"
        />
        <span class="min-w-0 flex-1">
          <span class="block truncate text-sm font-medium text-highlighted">
            {{ t.title }}
          </span>
          <span class="mt-0.5 block truncate text-xs text-muted">
            {{ projectName(t.project_id) }} · {{ WORK_STATUSES[t.status] }}
          </span>
          <span
            v-if="t.blocked_reason"
            class="mt-1 flex items-start gap-1 text-xs text-error"
          >
            <UIcon name="i-lucide-octagon-alert" class="mt-0.5 size-3.5" />
            {{ t.blocked_reason }}
          </span>
        </span>
        <span class="shrink-0 text-xs" :class="due(t.due_date).tone">
          {{ due(t.due_date).text }}
        </span>
        <span
          v-if="action"
          class="hidden shrink-0 rounded-md border border-primary/40 px-2.5 py-1 text-xs font-medium text-primary group-hover:bg-primary/10 sm:block"
        >
          {{ action }}
        </span>
        <UIcon
          v-else
          name="i-lucide-chevron-right"
          class="size-4 shrink-0 text-dimmed"
        />
      </NuxtLink>
    </li>
  </ul>
</template>
