<script setup lang="ts">
/** Upcoming meetings of the signed-in person; everyone may plan one. */
defineProps<{ standalone?: boolean }>();
type Meeting = {
  id: string;
  title: string;
  startsAt: string;
  duration: number;
  place: string | null;
  notes: string | null;
  revision: number;
  participants: { id: string; name: string }[];
  canEdit: boolean;
};
type Data = {
  canCreate: boolean;
  people: { id: string; name: string }[];
  meetings: Meeting[];
};

const data = ref<Data | null>(null);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);

async function load() {
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/meetings")) as unknown as Data;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Takimet nuk u ngarkuan.");
  }
}
onMounted(load);

const ZONE = "Europe/Budapest";
const part = (iso: string, options: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat("sq-AL", { timeZone: ZONE, ...options }).format(
    new Date(iso),
  );
// "sv-SE" writes YYYY-MM-DD HH:mm, which the form fields understand.
const localParts = (iso: string) =>
  new Intl.DateTimeFormat("sv-SE", {
    timeZone: ZONE,
    dateStyle: "short",
    timeStyle: "short",
  })
    .format(new Date(iso))
    .split(" ") as [string, string];
const time = (iso: string) => localParts(iso)[1];
const isLink = (place: string | null) => /^https:\/\//i.test(place || "");

const open = ref(false);
const saving = ref(false);
const formError = ref("");
const form = reactive({
  id: null as string | null,
  revision: 0,
  title: "",
  date: "",
  time: "10:00",
  duration: 30,
  place: "",
  notes: "",
  participants: [] as string[],
});
const durations = [15, 30, 45, 60, 90, 120].map((v) => ({
  value: v,
  label: `${v} minuta`,
}));
const peopleOptions = computed(() =>
  (data.value?.people || []).map((p) => ({ value: p.id, label: p.name })),
);
function edit(meeting: Meeting | null) {
  formError.value = "";
  const [date, at] = meeting ? localParts(meeting.startsAt) : ["", "10:00"];
  Object.assign(form, {
    id: meeting?.id || null,
    revision: meeting?.revision || 0,
    title: meeting?.title || "",
    date,
    time: at,
    duration: meeting?.duration || 30,
    place: meeting?.place || "",
    notes: meeting?.notes || "",
    participants: meeting?.participants.map((p) => p.id) || [],
  });
  open.value = true;
}
async function save() {
  saving.value = true;
  formError.value = "";
  try {
    await $fetch("/api/meetings", { method: "POST", body: { ...form } });
    open.value = false;
    successMessage.value = "";
    await load();
    successMessage.value = "Takimi u ruajt.";
  } catch (error) {
    formError.value = apiErrorMessage(error, "Takimi nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
const cancelling = ref<string | null>(null);
async function cancel(meeting: Meeting) {
  saving.value = true;
  try {
    await $fetch(`/api/meetings/${meeting.id}/cancel`, { method: "POST" });
    cancelling.value = null;
    successMessage.value = "";
    await load();
    successMessage.value = "Takimi u anulua.";
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Takimi nuk u anulua.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <HrPageHeader v-if="standalone" title="Takimet" icon="i-lucide-calendar-clock" description="Shiko orarin, pjesëmarrësit dhe detajet e takimeve të ardhshme.">
    <UButton v-if="data?.canCreate" icon="i-lucide-plus" label="Shto takim" @click="edit(null)" />
  </HrPageHeader>
  <UAlert v-if="standalone && !data && errorMessage" color="error" :description="errorMessage">
    <template #actions><UButton variant="outline" label="Provo përsëri" @click="load" /></template>
  </UAlert>
  <p v-else-if="standalone && !data" role="status" class="text-sm text-muted">Duke ngarkuar takimet…</p>
  <section
    v-if="data && (standalone || data.canCreate || data.meetings.length)"
    class="rounded-xl border border-default bg-default"
    aria-labelledby="meetings-title"
  >
    <div class="flex items-center justify-between gap-3 px-4 py-3 sm:px-5">
      <h2
        id="meetings-title"
        class="flex items-center gap-2 text-sm font-semibold text-highlighted"
      >
        <UIcon name="i-lucide-calendar-clock" class="size-4 text-primary" />
        {{ standalone ? 'Takimet e ardhshme' : 'Takimet' }}
        <UBadge v-if="standalone" color="neutral" variant="subtle">{{ data.meetings.length }}</UBadge>
      </h2>
      <UButton
        v-if="data.canCreate && !standalone"
        size="sm"
        variant="outline"
        icon="i-lucide-plus"
        label="Takim i ri"
        @click="edit(null)"
      />
    </div>
    <div
      v-if="!data.meetings.length"
      class="border-t border-default text-sm text-muted"
      :class="standalone ? 'px-4 py-12 text-center' : 'px-4 py-3 sm:px-5'"
    >
      <UIcon v-if="standalone" name="i-lucide-calendar-days" class="mb-2 size-8 text-primary" />
      <p :class="standalone ? 'font-medium text-highlighted' : ''">Nuk ke takime të planifikuara.</p>
      <p v-if="standalone" class="mt-1">Takimet ku je pjesëmarrës do të shfaqen këtu.</p>
    </div>
    <ul v-else class="divide-y divide-default border-t border-default">
      <li
        v-for="m in data.meetings"
        :key="m.id"
        class="flex flex-wrap items-center gap-4 px-4 py-3 sm:px-5"
      >
        <div
          class="w-14 shrink-0 rounded-lg bg-primary/10 py-1.5 text-center text-primary"
        >
          <span class="block text-lg font-bold leading-tight">{{
            part(m.startsAt, { day: "numeric" })
          }}</span>
          <span class="block text-[11px] uppercase">{{
            part(m.startsAt, { month: "short" })
          }}</span>
        </div>
        <div class="min-w-0 flex-1">
          <p class="break-words font-medium text-highlighted">{{ m.title }}</p>
          <p class="text-xs text-muted">
            {{ time(m.startsAt) }} · {{ m.duration }} min ·
            {{ m.participants.map((p) => p.name).join(", ") }}
          </p>
          <p v-if="m.place && !isLink(m.place)" class="text-xs text-muted">
            Vendi: {{ m.place }}
          </p>
          <p v-if="m.notes" class="break-words whitespace-pre-line text-xs text-muted">
            {{ m.notes }}
          </p>
        </div>
        <UButton
          v-if="isLink(m.place)"
          size="sm"
          icon="i-lucide-video"
          label="Hyr në takim"
          :to="m.place!"
          target="_blank"
        />
        <span v-if="m.canEdit" class="flex gap-1">
          <template v-if="cancelling === m.id">
            <UButton
              size="xs"
              color="error"
              label="Po, anuloje"
              :loading="saving"
              @click="cancel(m)"
            />
            <UButton
              size="xs"
              color="neutral"
              variant="ghost"
              label="Jo"
              @click="cancelling = null"
            />
          </template>
          <template v-else>
            <UButton
              size="xs"
              color="neutral"
              variant="ghost"
              icon="i-lucide-pencil"
              aria-label="Edito takimin"
              @click="edit(m)"
            />
            <UButton
              size="xs"
              color="error"
              variant="ghost"
              icon="i-lucide-x"
              aria-label="Anulo takimin"
              @click="cancelling = m.id"
            />
          </template>
        </span>
      </li>
    </ul>

    <UModal
      v-model:open="open"
      :title="form.id ? 'Edito takimin' : 'Takim i ri'"
    >
      <template #body>
        <form class="space-y-4" @submit.prevent="save">
          <UAlert
            v-if="formError"
            color="error"
            variant="subtle"
            :description="formError"
          />
          <UFormField label="Titulli" required>
            <UInput
              v-model="form.title"
              class="w-full"
              :maxlength="160"
              placeholder="p.sh. Takimi javor"
            />
          </UFormField>
          <div class="grid gap-3 sm:grid-cols-3">
            <UFormField label="Data" required>
              <UInput v-model="form.date" type="date" class="w-full" />
            </UFormField>
            <UFormField label="Ora" required>
              <UInput v-model="form.time" type="time" class="w-full" />
            </UFormField>
            <UFormField label="Zgjat">
              <USelect
                v-model="form.duration"
                :items="durations"
                class="w-full"
              />
            </UFormField>
          </div>
          <UFormField label="Pjesëmarrësit" required>
            <USelectMenu
              v-model="form.participants"
              :items="peopleOptions"
              value-key="value"
              multiple
              class="w-full"
              placeholder="Zgjidh personat"
            />
          </UFormField>
          <UFormField label="Vendi ose linku (opsional)">
            <UInput
              v-model="form.place"
              class="w-full"
              :maxlength="500"
              placeholder="Zyra, ose https://…"
            />
          </UFormField>
          <UFormField label="Shënime (opsional)">
            <UTextarea v-model="form.notes" class="w-full" :maxlength="2000" />
          </UFormField>
          <div class="flex justify-end gap-3">
            <UButton
              type="button"
              color="neutral"
              variant="ghost"
              label="Mbyll"
              @click="open = false"
            />
            <UButton
              type="submit"
              label="Ruaj"
              :loading="saving"
              :disabled="
                form.title.trim().length < 2 ||
                !form.date ||
                !form.participants.length
              "
            />
          </div>
        </form>
      </template>
    </UModal>
  </section>
</template>
