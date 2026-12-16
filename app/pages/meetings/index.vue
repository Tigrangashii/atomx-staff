<script setup lang="ts">
definePageMeta({ middleware: ["auth"] });
</script>

<template>
  <section class="hr-page space-y-5">
    <WorkspaceMeetings standalone />
  </section>
</template>
