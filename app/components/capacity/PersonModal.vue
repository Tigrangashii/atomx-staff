<script setup lang="ts">
import { formatDateSq } from "~~/shared/utils/okr";
import type { CapacityData, CapacityPerson } from "~/types/capacity";

const props = defineProps<{
  data: CapacityData;
  person: CapacityPerson | null;
}>();
const emit = defineEmits<{ changed: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const DAYS = ["Hën", "Mar", "Mër", "Enj", "Pre", "Sht", "Die"];
const form = reactive({
  departmentId: NONE,
  weeklyHours: undefined as number | undefined,
  workDays: [1, 2, 3, 4, 5] as number[],
});
const skill = reactive({ name: "", level: "3" });
const allocation = reactive({
  projectId: undefined as string | undefined,
  percent: undefined as number | undefined,
  startsOn: "",
  endsOn: "",
});
const busy = ref(false);
const errorMessage = ref("");
const departmentOptions = computed(() => [
  { value: NONE, label: "Pa departament" },
  ...props.data.departments.map((d) => ({ value: d.id, label: d.name })),
]);
const projectOptions = computed(() =>
  props.data.projects
    .filter(
      (p) =>
        props.person?.anyProject || props.person?.projectIds.includes(p.id),
    )
    .map((p) => ({ value: p.id, label: p.name })),
);
const levels = [1, 2, 3, 4, 5].map((n) => ({
  value: String(n),
  label: `Niveli ${n}`,
}));
const projectName = (id: string) =>
  props.data.projects.find((p) => p.id === id)?.name || "—";

watch(
  () => (open.value ? props.person?.id : null),
  (openId) => {
    const p = props.person;
    if (!openId || !p) return;
    errorMessage.value = "";
    Object.assign(form, {
      departmentId: p.departmentId || NONE,
      weeklyHours: p.schedule?.weeklyHours,
      workDays: [...(p.schedule?.workDays || [1, 2, 3, 4, 5])],
    });
    Object.assign(skill, { name: "", level: "3" });
    Object.assign(allocation, {
      projectId: undefined,
      percent: undefined,
      startsOn: props.data.today,
      endsOn: "",
    });
  },
);
function toggleDay(day: number) {
  form.workDays = form.workDays.includes(day)
    ? form.workDays.filter((d) => d !== day)
    : [...form.workDays, day].sort();
}
async function run(action: () => Promise<unknown>, done: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await action();
    emit("changed", done);
    return true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Veprimi dështoi.");
    return false;
  } finally {
    busy.value = false;
  }
}
const saveSchedule = () =>
  run(
    () =>
      $fetch(`/api/capacity/people/${props.person!.id}`, {
        method: "PATCH",
        body: {
          departmentId: form.departmentId === NONE ? null : form.departmentId,
          weeklyHours:
            typeof form.weeklyHours === "number" ? form.weeklyHours : null,
          workDays: form.workDays,
        },
      }),
    "Orari u ruajt.",
  );
const setSkill = (name: string, level: number | null) =>
  run(
    () =>
      $fetch(`/api/capacity/people/${props.person!.id}/skills`, {
        method: "POST",
        body: { name, level },
      }),
    level === null ? "Aftësia u hoq." : "Aftësia u ruajt.",
  );
async function addSkill() {
  if (await setSkill(skill.name, Number(skill.level))) skill.name = "";
}
async function addAllocation() {
  const ok = await run(
    () =>
      $fetch("/api/capacity/allocations", {
        method: "POST",
        body: { ...allocation, profileId: props.person!.id },
      }),
    "Alokimi u shtua.",
  );
  if (ok) allocation.projectId = undefined;
}
const removeAllocation = (id: string) =>
  run(
    () => $fetch(`/api/capacity/allocations/${id}`, { method: "DELETE" }),
    "Alokimi u hoq.",
  );
</script>

<template>
  <UModal
    v-model:open="open"
    :title="person?.name || 'Punonjësi'"
    :description="person?.position || undefined"
    :ui="{ content: 'sm:max-w-2xl' }"
  >
    <template #body>
      <div v-if="person" class="space-y-6 text-sm">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <section class="space-y-3">
          <h3 class="font-semibold text-highlighted">Orari dhe departamenti</h3>
          <div class="grid gap-3 sm:grid-cols-2">
            <UFormField label="Departamenti">
              <USelect
                v-model="form.departmentId"
                :items="departmentOptions"
                class="w-full"
              />
            </UFormField>
            <UFormField label="Orë në javë" hint="Bosh = i panjohur">
              <UInput
                v-model.number="form.weeklyHours"
                type="number"
                min="1"
                max="80"
                step="0.5"
                class="w-full"
              />
            </UFormField>
          </div>
          <div class="flex flex-wrap gap-1" role="group" aria-label="Ditët">
            <UButton
              v-for="(label, i) in DAYS"
              :key="label"
              size="xs"
              :variant="form.workDays.includes(i + 1) ? 'solid' : 'outline'"
              :aria-pressed="form.workDays.includes(i + 1)"
              :label="label"
              @click="toggleDay(i + 1)"
            />
          </div>
          <UButton
            size="sm"
            label="Ruaj orarin"
            :loading="busy"
            @click="saveSchedule"
          />
        </section>

        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Aftësitë</h3>
          <p v-if="!person.skills.length" class="text-muted">
            Ende pa aftësi të regjistruara.
          </p>
          <div v-else class="flex flex-wrap gap-2">
            <UButton
              v-for="s in person.skills"
              :key="s.name"
              size="xs"
              variant="subtle"
              color="neutral"
              trailing-icon="i-lucide-x"
              :label="`${s.name} · ${s.level}/5`"
              :aria-label="`Hiq aftësinë ${s.name}`"
              :disabled="busy"
              @click="setSkill(s.name, null)"
            />
          </div>
          <div class="flex flex-wrap gap-2">
            <UInput
              v-model="skill.name"
              list="atomx-skills"
              class="flex-1"
              :maxlength="80"
              placeholder="p.sh. Vue, Dizajn, Shitje"
            />
            <datalist id="atomx-skills">
              <option v-for="s in data.skills" :key="s.id" :value="s.name" />
            </datalist>
            <USelect v-model="skill.level" :items="levels" class="w-32" />
            <UButton
              variant="outline"
              label="Shto"
              :disabled="skill.name.trim().length < 2 || busy"
              @click="addSkill"
            />
          </div>
        </section>

        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Alokimi në projekte</h3>
          <p v-if="!person.allocations.length" class="text-muted">
            Pa alokime.
          </p>
          <div
            v-for="a in person.allocations"
            :key="a.id"
            class="flex items-center justify-between gap-2"
          >
            <span>
              {{ projectName(a.project_id) }} · {{ a.percent }}% ·
              {{ formatDateSq(a.starts_on) }} – {{ formatDateSq(a.ends_on) }}
            </span>
            <UButton
              v-if="data.canAllocate"
              size="xs"
              variant="ghost"
              color="error"
              icon="i-lucide-trash-2"
              aria-label="Hiq alokimin"
              :disabled="busy"
              @click="removeAllocation(a.id)"
            />
          </div>
          <template v-if="data.canAllocate">
            <p v-if="!projectOptions.length" class="text-xs text-muted">
              Së pari cakto personin te një projekt.
            </p>
            <div v-else class="grid gap-2 sm:grid-cols-2">
              <USelect
                v-model="allocation.projectId"
                :items="projectOptions"
                placeholder="Projekti"
                aria-label="Projekti"
              />
              <UInput
                v-model.number="allocation.percent"
                type="number"
                min="1"
                max="100"
                placeholder="Përqindja"
                aria-label="Përqindja"
              />
              <UInput
                v-model="allocation.startsOn"
                type="date"
                aria-label="Fillon"
              />
              <UInput
                v-model="allocation.endsOn"
                type="date"
                aria-label="Mbaron"
              />
              <UButton
                class="justify-center sm:col-span-2"
                variant="outline"
                label="Shto alokimin"
                :disabled="
                  !allocation.projectId ||
                  !allocation.percent ||
                  !allocation.endsOn ||
                  busy
                "
                @click="addAllocation"
              />
            </div>
          </template>
        </section>
      </div>
    </template>
  </UModal>
</template>
