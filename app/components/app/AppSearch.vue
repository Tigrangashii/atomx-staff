<script setup lang="ts">
type Result = { kind: string; id: string; label: string; to: string };

const open = ref(false);
const term = ref("");
const results = ref<Result[]>([]);
const loading = ref(false);
const failed = ref(false);

defineShortcuts({ meta_k: () => (open.value = !open.value) });

let timer: ReturnType<typeof setTimeout> | undefined;
let latest = 0;
watch(term, (value) => {
  clearTimeout(timer);
  const request = ++latest;
  const q = value.trim();
  failed.value = false;
  if (!q) {
    results.value = [];
    loading.value = false;
    return;
  }
  loading.value = true;
  // Wait for a pause in typing before asking the server.
  timer = setTimeout(async () => {
    try {
      const data = await $fetch<{ results: Result[] }>("/api/search", {
        query: { q },
      });
      if (request === latest) results.value = data.results;
    } catch {
      if (request === latest) {
        results.value = [];
        failed.value = true;
      }
    } finally {
      if (request === latest) loading.value = false;
    }
  }, 250);
});
watch(open, (isOpen) => {
  if (isOpen) term.value = "";
});
onBeforeUnmount(() => clearTimeout(timer));

const icons: Record<string, string> = {
  Projekti: "i-lucide-folder-kanban",
  Detyra: "i-lucide-square-check",
  Milestone: "i-lucide-flag",
  Objektivi: "i-lucide-target",
  Rreziku: "i-lucide-shield-alert",
  Kontakti: "i-lucide-handshake",
};
const groups = computed(() => [
  {
    id: "results",
    // The server already filtered them.
    ignoreFilter: true,
    items: results.value.map((r) => ({
      label: r.label,
      suffix: r.kind,
      icon: icons[r.kind],
      onSelect: () => {
        open.value = false;
        navigateTo(r.to);
      },
    })),
  },
]);
const emptyText = computed(() => {
  if (failed.value) return "Kërkimi dështoi. Provo përsëri.";
  if (!term.value.trim()) return "Shkruaj emrin ose numrin e detyrës.";
  return loading.value ? "Duke kërkuar…" : "Asgjë nuk u gjet.";
});
</script>

<template>
  <UButton
    color="neutral"
    variant="outline"
    icon="i-lucide-search"
    aria-label="Kërko"
    class="cursor-pointer"
    @click="open = true"
  >
    <span class="hidden sm:inline">Kërko</span>
    <UKbd class="hidden md:inline-flex" value="ctrl" />
    <UKbd class="hidden md:inline-flex" value="K" />
  </UButton>
  <UModal v-model:open="open" title="Kërko" :ui="{ content: 'sm:max-w-xl' }">
    <template #content>
      <UCommandPalette
        v-model:search-term="term"
        :groups="groups"
        :loading="loading"
        placeholder="Projekte, detyra, objektiva, rreziqe…"
        class="h-96"
        close
        @update:open="open = $event"
      >
        <template #empty>
          <p class="py-6 text-center text-sm text-muted">{{ emptyText }}</p>
        </template>
      </UCommandPalette>
    </template>
  </UModal>
</template>
