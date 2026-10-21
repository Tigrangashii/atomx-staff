<script setup lang="ts">
import { staffPhotoSource } from "~~/shared/utils/staff-photo";
const props = withDefaults(
  defineProps<{
    name: string;
    employeeId?: string | null;
    photo?: string | null;
    size?: number;
  }>(),
  { size: 36 },
);
const failed = ref(false);
const source = computed(() => staffPhotoSource(props.employeeId, props.photo));
watch(source, () => {
  failed.value = false;
});
const initials = computed(
  () =>
    props.name
      .trim()
      .split(/\s+/)
      .slice(0, 2)
      .map((word) => word[0])
      .join("")
      .toLocaleUpperCase("sq-AL") || "—",
);
</script>
<template>
  <span
    class="inline-flex shrink-0 items-center justify-center overflow-hidden rounded-full bg-primary/10 font-semibold text-primary"
    :style="{ width: `${size}px`, height: `${size}px` }"
  >
    <img
      v-if="source && !failed"
      :src="source"
      :alt="`Fotografia e ${name}`"
      loading="lazy"
      :width="size"
      :height="size"
      class="h-full w-full object-cover"
      @error="failed = true"
    />
    <span v-else aria-hidden="true">{{ initials }}</span>
  </span>
</template>
