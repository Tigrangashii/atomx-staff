<script setup lang="ts">
/**
 * AI proposals for tasks nobody owns. They are only suggestions: a task is
 * given to someone when the Director presses "Cakto".
 */
const props = defineProps<{ count: number }>();
const emit = defineEmits<{ assigned: [message: string] }>();

type Proposal = {
  taskId: string;
  number: number;
  title: string;
  projectId: string;
  projectName: string;
  personId: string | null;
  personName: string | null;
  reason: string;
};
const proposals = ref<Proposal[] | null>(null);
const total = ref(0);
const shown = ref(0);
const loading = ref(false);
const assigning = ref<string | null>(null);
const errorMessage = ref("");
useFeedbackToast(null, errorMessage);

async function suggest() {
  loading.value = true;
  errorMessage.value = "";
  try {
    const result = await $fetch<{
      proposals: Proposal[];
      total: number;
      shown: number;
    }>("/api/assistant/assignments", { method: "POST" });
    proposals.value = result.proposals;
    total.value = result.total;
    shown.value = result.shown;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "AI nuk propozoi dot.");
  } finally {
    loading.value = false;
  }
}
const dismiss = (p: Proposal) =>
  (proposals.value = (proposals.value || []).filter((x) => x !== p));

async function assign(p: Proposal) {
  if (!p.personId) return;
  assigning.value = p.taskId;
  errorMessage.value = "";
  try {
    await $fetch(`/api/projects/${p.projectId}/work/bulk`, {
      method: "POST",
      body: { itemIds: [p.taskId], assigneeId: p.personId },
    });
    dismiss(p);
    emit("assigned", `Detyra #${p.number} iu caktua ${p.personName}.`);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Detyra nuk u caktua.");
  } finally {
    assigning.value = null;
  }
}
</script>

<template>
  <section
    class="space-y-3 rounded-2xl border border-default bg-default p-4"
    aria-labelledby="assign-title"
  >
    <div class="flex flex-wrap items-center justify-between gap-3">
      <div>
        <h2 id="assign-title" class="font-semibold text-highlighted">
          Detyra pa përgjegjës ({{ props.count }})
        </h2>
        <p class="text-xs text-muted">
          AI propozon kush ta marrë secila, nga njerëzit e projektit dhe orët e
          tyre të lira. Ti e miraton me "Cakto".
        </p>
      </div>
      <UButton
        icon="i-lucide-sparkles"
        :label="proposals ? 'Propozo përsëri' : 'Propozo përgjegjës'"
        variant="outline"
        :loading="loading"
        @click="suggest"
      />
    </div>

    <template v-if="proposals">
      <p v-if="!proposals.length" class="text-sm text-muted">
        AI nuk dha propozime të vlefshme. Provo përsëri.
      </p>
      <ul v-else class="divide-y divide-default">
        <li
          v-for="p in proposals"
          :key="p.taskId"
          class="flex flex-wrap items-center gap-3 py-3"
        >
          <div class="min-w-0 flex-1">
            <p class="font-medium text-highlighted">
              #{{ p.number }} {{ p.title }}
              <span class="font-normal text-muted">· {{ p.projectName }}</span>
            </p>
            <p class="text-sm">
              <template v-if="p.personName">
                Propozim: <strong>{{ p.personName }}</strong>
              </template>
              <strong v-else class="text-warning">
                Askush nuk është i përshtatshëm
              </strong>
            </p>
            <p class="text-xs text-muted">{{ p.reason }}</p>
          </div>
          <div class="flex gap-2">
            <UButton
              v-if="p.personId"
              size="sm"
              icon="i-lucide-user-check"
              label="Cakto"
              :loading="assigning === p.taskId"
              @click="assign(p)"
            />
            <UButton
              size="sm"
              color="neutral"
              variant="ghost"
              label="Hiqe"
              @click="dismiss(p)"
            />
          </div>
        </li>
      </ul>
      <p v-if="total > shown" class="text-xs text-muted">
        U analizuan {{ shown }} nga {{ total }} detyra, më urgjentet. Kur t'i
        caktosh, kliko "Propozo përsëri" për të tjerat.
      </p>
    </template>
  </section>
</template>
