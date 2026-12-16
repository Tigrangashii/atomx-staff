<script setup lang="ts">
/** Teams: named groups with one lead. The Director and HR manage them. */
type Team = {
  id: string;
  name: string;
  leadId: string | null;
  leadName: string | null;
  members: { id: string; name: string }[];
};
type Data = {
  canManage: boolean;
  people: { id: string; name: string }[];
  teams: Team[];
};
const NONE = "__none";
const data = ref<Data | null>(null);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
async function load() {
  try {
    data.value = (await $fetch("/api/teams")) as unknown as Data;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Ekipet nuk u ngarkuan.");
  }
}
onMounted(load);

const open = ref(false);
const saving = ref(false);
const formError = ref("");
const form = reactive({
  id: null as string | null,
  name: "",
  leadId: NONE,
  members: [] as string[],
});
const peopleOptions = computed(() =>
  (data.value?.people || []).map((p) => ({ value: p.id, label: p.name })),
);
const leadOptions = computed(() => [
  { value: NONE, label: "Pa përgjegjës" },
  ...peopleOptions.value,
]);
function edit(team: Team | null) {
  formError.value = "";
  Object.assign(form, {
    id: team?.id || null,
    name: team?.name || "",
    leadId: team?.leadId || NONE,
    members: team?.members.map((m) => m.id) || [],
  });
  open.value = true;
}
async function save(active = true) {
  saving.value = true;
  formError.value = "";
  try {
    await $fetch("/api/teams", {
      method: "POST",
      body: {
        ...form,
        leadId: form.leadId === NONE ? null : form.leadId,
        active,
      },
    });
    open.value = false;
    successMessage.value = "";
    await load();
    successMessage.value = active ? "Ekipi u ruajt." : "Ekipi u mbyll.";
  } catch (error) {
    formError.value = apiErrorMessage(error, "Ekipi nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <section v-if="data" class="space-y-3" aria-labelledby="teams-title">
    <div class="flex items-center justify-between gap-3">
      <h2 id="teams-title" class="font-semibold text-highlighted">Ekipet</h2>
      <UButton
        v-if="data.canManage"
        size="sm"
        variant="outline"
        icon="i-lucide-plus"
        label="Ekip i ri"
        @click="edit(null)"
      />
    </div>
    <p v-if="!data.teams.length" class="text-sm text-muted">Ende pa ekipe.</p>
    <ul v-else class="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
      <li
        v-for="t in data.teams"
        :key="t.id"
        class="space-y-2 rounded-xl border border-default bg-default p-4"
      >
        <div class="flex items-start justify-between gap-2">
          <div class="min-w-0">
            <h3 class="font-medium text-highlighted">{{ t.name }}</h3>
            <p class="text-xs text-muted">
              Përgjegjës: {{ t.leadName || "pa caktuar" }}
            </p>
          </div>
          <UButton
            v-if="data.canManage"
            size="xs"
            color="neutral"
            variant="ghost"
            icon="i-lucide-pencil"
            :aria-label="`Edito ekipin ${t.name}`"
            @click="edit(t)"
          />
        </div>
        <div class="flex flex-wrap gap-1">
          <UBadge
            v-for="m in t.members"
            :key="m.id"
            color="neutral"
            variant="subtle"
            >{{ m.name }}</UBadge
          >
          <span v-if="!t.members.length" class="text-xs text-muted"
            >Pa anëtarë</span
          >
        </div>
      </li>
    </ul>

    <UModal v-model:open="open" :title="form.id ? 'Edito ekipin' : 'Ekip i ri'">
      <template #body>
        <form class="space-y-4" @submit.prevent="save()">
          <UAlert
            v-if="formError"
            color="error"
            variant="subtle"
            :description="formError"
          />
          <UFormField label="Emri i ekipit" required>
            <UInput
              v-model="form.name"
              class="w-full"
              :maxlength="120"
              placeholder="p.sh. Ekipi Framic"
            />
          </UFormField>
          <UFormField label="Përgjegjësi">
            <USelect
              v-model="form.leadId"
              :items="leadOptions"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Anëtarët">
            <USelectMenu
              v-model="form.members"
              :items="peopleOptions"
              value-key="value"
              multiple
              class="w-full"
              placeholder="Zgjidh personat"
            />
          </UFormField>
          <div class="flex justify-between gap-3">
            <UButton
              v-if="form.id"
              type="button"
              color="error"
              variant="ghost"
              label="Mbylle ekipin"
              :disabled="saving"
              @click="save(false)"
            />
            <span v-else />
            <UButton
              type="submit"
              label="Ruaj"
              :loading="saving"
              :disabled="form.name.trim().length < 2"
            />
          </div>
        </form>
      </template>
    </UModal>
  </section>
</template>
