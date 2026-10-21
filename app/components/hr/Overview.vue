<script setup lang="ts">
defineProps<{
  items: {
    label: string;
    value: string | number;
    icon: string;
    tone?: "primary" | "success" | "warning" | "neutral";
  }[];
  loading?: boolean;
}>();
</script>
<template>
  <div class="hr-overview">
    <div v-for="item in items" :key="item.label" class="hr-metric">
      <span
        class="hr-metric-icon"
        :class="
          item.tone === 'success'
            ? 'text-success bg-success/10'
            : item.tone === 'warning'
              ? 'text-warning bg-warning/10'
              : item.tone === 'neutral'
                ? 'text-muted bg-elevated'
                : 'text-primary bg-primary/10'
        "
        aria-hidden="true"
        ><UIcon :name="item.icon" class="size-5"
      /></span>
      <div class="min-w-0">
        <p class="hr-metric-label">{{ item.label }}</p>
        <USkeleton v-if="loading" class="mt-1 h-7 w-12" />
        <p v-else class="hr-metric-value">{{ item.value }}</p>
      </div>
    </div>
  </div>
</template>
