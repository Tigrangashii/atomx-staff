<script setup lang="ts">
import { caseColor, caseStateLabels, type CaseState } from "~~/shared/types/hr";
defineProps<{ state: CaseState }>();
const icons: Record<CaseState, string> = {
  approved: "i-lucide-circle-check",
  rejected: "i-lucide-circle-x",
  returned: "i-lucide-rotate-cw",
  submitted: "i-lucide-clock-3",
  under_review: "i-lucide-loader-circle",
  legacy: "i-lucide-archive",
  cancelled: "i-lucide-circle-minus",
};
</script>
<template>
  <UBadge
    :color="caseColor(state)"
    variant="subtle"
    :icon="icons[state]"
    class="whitespace-nowrap rounded-full px-2.5 py-1 font-medium"
    >{{ caseStateLabels[state] }}</UBadge
  >
</template>
