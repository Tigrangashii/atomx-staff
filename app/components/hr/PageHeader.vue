<script setup lang="ts">
defineProps<{ title: string; description: string; icon: string }>();
</script>
<template>
  <header class="hr-page-heading">
    <div class="flex min-w-0 items-start gap-4">
      <span class="hr-page-icon" aria-hidden="true"
        ><UIcon :name="icon" class="size-6"
      /></span>
      <div class="min-w-0">
        <p class="hr-eyebrow">AtomX Staff / Menaxhimi i ekipit</p>
        <h2>{{ title }}</h2>
        <p class="hr-description">{{ description }}</p>
      </div>
    </div>
    <div v-if="$slots.default" class="hr-heading-actions"><slot /></div>
  </header>
</template>
