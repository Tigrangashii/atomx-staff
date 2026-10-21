<script setup lang="ts">
defineProps<{
  name: string;
  employeeId?: string | null;
  photo?: string | null;
}>();
</script>
<template>
  <span class="inline-flex items-center gap-2.5"
    ><HrAvatar
      class="hr-person-avatar"
      :name="name"
      :employee-id="employeeId"
      :photo="photo"
    />
    <span class="font-medium text-highlighted">{{
      name || "Punëtori"
    }}</span></span
  >
</template>
