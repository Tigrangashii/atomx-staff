<script setup lang="ts">
withDefaults(
  defineProps<{ title?: string; description?: string; icon?: string }>(),
  {
    title: "Nuk u gjet asnjë rezultat",
    description:
      "Provo të ndryshosh filtrat ose të kërkosh me një emër tjetër.",
    icon: "i-lucide-search-x",
  },
);
</script>
<template>
  <div class="hr-empty-state">
    <span class="hr-empty-icon"><UIcon :name="icon" class="size-6" /></span>
    <p class="font-semibold text-highlighted">{{ title }}</p>
    <p class="mt-1 max-w-sm text-sm leading-relaxed text-muted">
      {{ description }}
    </p>
  </div>
</template>
