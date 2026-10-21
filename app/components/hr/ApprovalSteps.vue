<script setup lang="ts">
import { actionLabels, type HrCase } from "~~/shared/types/hr";
defineProps<{ item: HrCase }>();
function icon(decision: string | null, active: boolean) {
  return decision === "approve"
    ? "i-lucide-circle-check"
    : decision === "reject"
      ? "i-lucide-circle-x"
      : decision === "return"
        ? "i-lucide-rotate-cw"
        : decision === "escalate"
          ? "i-lucide-send"
          : active
            ? "i-lucide-clock-3"
            : "i-lucide-minus";
}
</script>
<template>
  <div
    v-if="item.kind !== 'disciplinary'"
    class="flex items-center gap-2 whitespace-nowrap text-xs"
  >
    <span
      class="flex items-center gap-1.5"
      :title="
        item.hr_decision ? actionLabels[item.hr_decision] : 'Në pritje te HR'
      "
    >
      <span class="text-muted">HR</span>
      <UIcon
        :name="
          icon(
            item.hr_decision,
            item.stage === 'hr' &&
              ['submitted', 'under_review'].includes(item.state),
          )
        "
        class="size-4"
        :class="
          item.hr_decision === 'reject'
            ? 'text-error'
            : item.hr_decision === 'return'
              ? 'text-warning'
              : item.hr_decision === 'escalate'
                ? 'text-primary'
                : item.hr_decision
                  ? 'text-success'
                  : 'text-muted'
        "
      />
    </span>
    <template v-if="item.kind !== 'equipment'">
      <UIcon name="i-lucide-arrow-right" class="size-3 text-dimmed" />
      <span
        class="flex items-center gap-1.5"
        :title="
          item.director_decision
            ? actionLabels[item.director_decision]
            : item.stage === 'director'
              ? 'Në pritje te Drejtori'
              : 'Nuk është dërguar te Drejtori'
        "
      >
        <span class="text-muted">Drejtori</span>
        <UIcon
          :name="
            icon(
              item.director_decision,
              item.stage === 'director' &&
                ['submitted', 'under_review'].includes(item.state),
            )
          "
          class="size-4"
          :class="
            item.director_decision === 'approve'
              ? 'text-success'
              : item.director_decision === 'reject'
                ? 'text-error'
                : item.director_decision === 'return'
                  ? 'text-warning'
                  : 'text-muted'
          "
        />
      </span>
    </template>
  </div>
</template>
