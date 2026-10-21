<script setup lang="ts">
import { readAllRows } from "~~/shared/utils/read-all-rows";
type Project = {
  id: string;
  name: string;
  description: string | null;
  detailed_description: string | null;
  is_active: boolean;
  created_at: string;
};
definePageMeta({ middleware: ["auth", "permissions"] });
const supabase = useSupabaseClient();
const projects = ref<Project[]>([]);
const role = ref<"owner" | "manager" | "user">("user");
const loading = ref(true);
const saving = ref(false);
const modalOpen = ref(false);
const deleteModalOpen = ref(false);
const projectToDelete = ref<Project | null>(null);
const deletingProject = ref(false);
const editingId = ref<string | null>(null);
const errorMessage = ref("");
const successMessage = ref("");
const searchQuery = ref("");
const statusFilter = ref("all");
const filteredProjects = computed(() => {
  const query = searchQuery.value.trim().toLocaleLowerCase("sq-AL");
  return projects.value.filter(
    (project) =>
      (statusFilter.value === "all" ||
        project.is_active === (statusFilter.value === "active")) &&
      (!query ||
        `${project.name} ${project.description || ""}`
          .toLocaleLowerCase("sq-AL")
          .includes(query)),
  );
});
const projectFilters = computed(() => [
  { value: "all", label: "Të gjitha", count: projects.value.length },
  {
    value: "active",
    label: "Aktive",
    count: projects.value.filter((p) => p.is_active).length,
  },
  {
    value: "inactive",
    label: "Joaktive",
    count: projects.value.filter((p) => !p.is_active).length,
  },
]);
const { page, pageRows } = useHrPagination(filteredProjects);
function clearFilters() {
  searchQuery.value = "";
  statusFilter.value = "all";
}
const form = reactive({
  name: "",
  description: "",
  detailedDescription: "",
  isActive: true,
});

function openCreate() {
  editingId.value = null;
  Object.assign(form, {
    name: "",
    description: "",
    detailedDescription: "",
    isActive: true,
  });
  errorMessage.value = "";
  modalOpen.value = true;
}
function openEdit(project: Project) {
  editingId.value = project.id;
  Object.assign(form, {
    name: project.name,
    description: project.description || "",
    detailedDescription: project.detailed_description || "",
    isActive: project.is_active,
  });
  errorMessage.value = "";
  modalOpen.value = true;
}
let loadVersion = 0;
onBeforeUnmount(() => {
  ++loadVersion;
});
async function loadProjects() {
  const version = ++loadVersion;
  loading.value = true;
  errorMessage.value = "";
  try {
    const [profile, rows] = await Promise.all([
      (async () => {
        const { data: authData, error: authError } =
          await supabase.auth.getUser();
        if (authError || !authData.user?.id)
          throw new Error("Sesioni ka skaduar. Kyçu përsëri.");
        const { data, error } = await supabase
          .from("profiles")
          .select("role")
          .eq("id", authData.user.id)
          .maybeSingle();
        if (error) throw error;
        return data;
      })(),
      readAllRows<Project>((from, to) =>
        supabase
          .from("projects")
          .select(
            "id, name, description, detailed_description, is_active, created_at",
          )
          .order("name")
          .order("id")
          .range(from, to),
      ),
    ]);
    if (version !== loadVersion) return;
    role.value = profile?.role || "user";
    projects.value = rows;
  } catch (error: any) {
    if (version === loadVersion)
      errorMessage.value = error.message || "Projektet nuk u ngarkuan.";
  } finally {
    if (version === loadVersion) loading.value = false;
  }
}
async function saveProject() {
  errorMessage.value = "";
  successMessage.value = "";
  if (!form.name.trim()) {
    errorMessage.value = "Shkruaj emrin e projektit.";
    return;
  }
  saving.value = true;
  const payload = {
    name: form.name.trim(),
    description: form.description.trim() || null,
    detailed_description: form.detailedDescription.trim() || null,
    is_active: form.isActive,
  };
  const result = editingId.value
    ? await supabase.from("projects").update(payload).eq("id", editingId.value)
    : await supabase.from("projects").insert(payload);
  saving.value = false;
  if (result.error) {
    errorMessage.value = result.error.message;
    return;
  }
  modalOpen.value = false;
  successMessage.value = editingId.value
    ? "Projekti u përditësua."
    : "Projekti u shtua.";
  await loadProjects();
}
function askDeleteProject(project: Project) {
  projectToDelete.value = project;
  deleteModalOpen.value = true;
}

function cancelDeleteProject() {
  if (deletingProject.value) return;
  deleteModalOpen.value = false;
  projectToDelete.value = null;
}

async function confirmDeleteProject() {
  const project = projectToDelete.value;
  if (!project) return;

  deletingProject.value = true;
  errorMessage.value = "";
  successMessage.value = "";
  const { error } = await supabase
    .from("projects")
    .delete()
    .eq("id", project.id);
  if (error) errorMessage.value = error.message;
  else {
    successMessage.value = "Projekti u fshi.";
    deleteModalOpen.value = false;
    projectToDelete.value = null;
    await loadProjects();
  }
  deletingProject.value = false;
}
function projectActions(project: Project) {
  return [
    {
      label: "Edito projektin",
      icon: "i-lucide-pencil",
      onSelect: () => openEdit(project),
    },
    {
      label: "Fshi projektin",
      icon: "i-lucide-trash-2",
      color: "error" as const,
      onSelect: () => askDeleteProject(project),
    },
  ];
}
onMounted(loadProjects);
</script>

<template>
  <section class="hr-page projects-page space-y-5">
    <HrPageHeader
      title="Projektet"
      description="Projektet e ekipit, përmbledhjet dhe materialet e punës në një vend."
      icon="i-lucide-folder-kanban"
    >
      <UButton
        v-if="role === 'owner'"
        label="Shto projekt"
        icon="i-lucide-plus"
        @click="openCreate"
      />
    </HrPageHeader>
    <UAlert
      v-if="successMessage"
      color="success"
      variant="subtle"
      :description="successMessage"
    /><UAlert
      v-if="errorMessage"
      color="error"
      variant="subtle"
      title="Gabim"
      :description="errorMessage"
    />
    <div
      class="hr-filter-panel projects-filters border border-default bg-default p-3 sm:p-4"
    >
      <UInput
        v-model="searchQuery"
        icon="i-lucide-search"
        placeholder="Kërko projektin sipas emrit ose përshkrimit..."
        aria-label="Kërko projektin"
        class="w-full sm:max-w-lg sm:flex-1"
      />
      <div
        class="projects-filter-tabs"
        role="group"
        aria-label="Filtro projektet sipas statusit"
      >
        <button
          v-for="filter in projectFilters"
          :key="filter.value"
          type="button"
          :aria-pressed="statusFilter === filter.value"
          :disabled="loading"
          @click="statusFilter = filter.value"
        >
          {{ filter.label }}<span>{{ loading ? "—" : filter.count }}</span>
        </button>
      </div>
    </div>
    <UCard class="hr-card">
      <template #header>
        <div class="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h3 class="font-semibold text-highlighted">Lista e projekteve</h3>
            <p class="mt-1 text-xs text-muted" aria-live="polite">
              {{
                loading
                  ? "Duke ngarkuar projektet..."
                  : `${filteredProjects.length} projekte sipas filtrave të zgjedhur.`
              }}
            </p>
          </div>
          <span class="flex items-center gap-2 text-xs text-muted"
            ><UIcon
              name="i-lucide-folder-open"
              class="size-4 text-primary"
            />Hap Workspace për detaje dhe dokumente</span
          >
        </div>
      </template>
      <div
        v-if="loading"
        class="space-y-3"
        aria-label="Duke ngarkuar projektet"
        aria-busy="true"
      >
        <USkeleton v-for="i in 3" :key="i" class="h-14 w-full" />
      </div>
      <div v-else-if="!filteredProjects.length">
        <HrEmptyState
          :title="
            searchQuery || statusFilter !== 'all'
              ? 'Nuk u gjet asnjë projekt'
              : 'Ende pa projekte'
          "
          :description="
            searchQuery || statusFilter !== 'all'
              ? 'Provo një emër tjetër ose ndrysho filtrin e statusit.'
              : 'Projektet në të cilat ke qasje do të shfaqen këtu.'
          "
          icon="i-lucide-folder-search"
        />
        <div
          v-if="searchQuery || statusFilter !== 'all'"
          class="flex justify-center pb-6"
        >
          <UButton
            label="Pastro filtrat"
            icon="i-lucide-filter-x"
            variant="outline"
            color="neutral"
            @click="clearFilters"
          />
        </div>
      </div>
      <div v-else class="hr-table-wrap">
        <table
          class="hr-data-table projects-table w-full min-w-[900px] text-left text-sm"
          aria-label="Lista e projekteve"
        >
          <caption class="sr-only">
            Emri i projektit, përshkrimi i shkurtër, statusi, Workspace dhe
            progresi mujor.
          </caption>
          <thead class="text-xs uppercase">
            <tr>
              <th scope="col" class="projects-name-column px-4 py-3">
                Projekti
              </th>
              <th scope="col" class="px-4 py-3">Përshkrimi</th>
              <th scope="col" class="w-28 px-4 py-3">Statusi</th>
              <th scope="col" class="w-36 px-4 py-3">Progresi</th>
              <th scope="col" class="w-44 px-4 py-3">Workspace</th>
              <th
                v-if="role === 'owner'"
                scope="col"
                class="w-20 px-4 py-3 text-center"
              >
                Veprime
              </th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="project in pageRows" :key="project.id" class="group">
              <td class="px-4 py-4 font-medium text-highlighted">
                <NuxtLink
                  class="projects-name-link flex items-center gap-3 hover:text-primary"
                  :to="`/projects/${project.id}`"
                  ><span class="projects-folder-icon" aria-hidden="true"
                    ><UIcon
                      name="i-lucide-folder-kanban"
                      class="size-5" /></span
                  ><span>{{ project.name }}</span></NuxtLink
                >
              </td>
              <td class="px-4 py-4 text-muted">
                <p class="projects-description whitespace-pre-line leading-6">
                  {{ project.description || "Pa përshkrim të shkurtër." }}
                </p>
              </td>
              <td class="px-4 py-4">
                <UBadge
                  :color="project.is_active ? 'success' : 'neutral'"
                  variant="subtle"
                  class="gap-1.5"
                  :icon="
                    project.is_active
                      ? 'i-lucide-circle-check'
                      : 'i-lucide-circle-pause'
                  "
                  >{{ project.is_active ? "Aktiv" : "Joaktiv" }}</UBadge
                >
              </td>
              <td class="px-4 py-4">
                <UButton
                  size="sm"
                  color="neutral"
                  variant="outline"
                  label="Progresi"
                  icon="i-lucide-chart-no-axes-combined"
                  :to="`/projects/${project.id}/progress`"
                />
              </td>
              <td class="px-4 py-4">
                <UButton
                  size="sm"
                  color="primary"
                  variant="soft"
                  label="Workspace"
                  icon="i-lucide-folder-open"
                  trailing-icon="i-lucide-arrow-up-right"
                  :to="`/projects/${project.id}`"
                />
              </td>
              <td v-if="role === 'owner'" class="px-4 py-4 text-center">
                <UDropdownMenu
                  :items="projectActions(project)"
                  :content="{ align: 'end' }"
                  :ui="{ content: 'w-48' }"
                  ><UButton
                    size="sm"
                    color="neutral"
                    variant="ghost"
                    icon="i-lucide-ellipsis-vertical"
                    class="size-8 cursor-pointer justify-center rounded-full border border-default"
                    :aria-label="`Veprime për ${project.name}`"
                /></UDropdownMenu>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <template v-if="!loading" #footer
        ><HrTableFooter
          v-model:page="page"
          :total="filteredProjects.length"
          :printing="false"
      /></template>
    </UCard>
    <UModal
      v-model:open="modalOpen"
      :title="editingId ? 'Edito projektin' : 'Shto projekt'"
      description="Emri dhe përshkrimi i shkurtër shfaqen në listën e projekteve."
      ><template #body
        ><form class="space-y-4" @submit.prevent="saveProject">
          <UFormField label="Emri i projektit" required
            ><UInput
              v-model="form.name"
              class="w-full"
              placeholder="p.sh. AtomX HR Platform" /></UFormField
          ><UFormField label="Përshkrimi i shkurtër"
            ><UTextarea
              v-model="form.description"
              :rows="4"
              class="w-full"
              placeholder="Përmblidh qëllimin e projektit në disa pika të shkurtra." /></UFormField
          ><UCheckbox v-model="form.isActive" label="Projekti është aktiv" />
          <div class="flex justify-end gap-3 pt-3">
            <UButton
              color="neutral"
              variant="ghost"
              label="Anulo"
              type="button"
              @click="modalOpen = false"
            /><UButton
              type="submit"
              :label="editingId ? 'Ruaj ndryshimet' : 'Shto projektin'"
              :loading="saving"
            />
          </div></form></template
    ></UModal>

    <UModal v-model:open="deleteModalOpen" title="Fshi projektin">
      <template #body>
        <div class="space-y-4">
          <p class="text-sm text-muted">
            A deshiron ta fshish projektin
            <span class="font-semibold text-highlighted">
              {{ projectToDelete?.name }}
            </span>
            ? Ky veprim nuk mund te kthehet mbrapa.
          </p>

          <div class="flex justify-end gap-2">
            <UButton
              color="neutral"
              variant="ghost"
              label="Anulo"
              :disabled="deletingProject"
              @click="cancelDeleteProject"
            />
            <UButton
              color="error"
              label="Fshi projektin"
              :loading="deletingProject"
              @click="confirmDeleteProject"
            />
          </div>
        </div>
      </template>
    </UModal>
  </section>
</template>

<style scoped>
.projects-filters {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 16px;
}
.projects-filter-tabs {
  display: flex;
  align-items: center;
  gap: 4px;
  padding: 4px;
  border: 1px solid var(--border);
  border-radius: 11px;
  background: var(--background);
}
.projects-filter-tabs button {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 7px 12px;
  border-radius: 7px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 500;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    color 0.15s ease;
}
.projects-filter-tabs button[aria-pressed="true"] {
  background: var(--surface);
  color: var(--ui-primary);
  box-shadow: 0 1px 4px rgb(23 32 51 / 8%);
}
.projects-filter-tabs button:hover:not(:disabled) {
  color: var(--ui-primary);
}
.projects-filter-tabs button:disabled {
  cursor: wait;
}
.projects-filter-tabs button:focus-visible,
.projects-name-link:focus-visible {
  outline: 2px solid var(--ui-primary);
  outline-offset: 3px;
}
.projects-filter-tabs button > span {
  min-width: 22px;
  padding: 1px 5px;
  border-radius: 5px;
  background: var(--primary-soft);
  color: var(--ui-primary);
  font-size: 10px;
  font-variant-numeric: tabular-nums;
}
.projects-table {
  table-layout: fixed;
}
.projects-name-column {
  width: 260px;
}
.projects-name-link {
  line-height: 1.6;
  overflow-wrap: anywhere;
}
.projects-folder-icon {
  display: grid;
  place-items: center;
  flex-shrink: 0;
  width: 40px;
  height: 40px;
  border: 1px solid color-mix(in srgb, var(--ui-primary) 14%, transparent);
  border-radius: 11px;
  background: var(--primary-soft);
  color: var(--ui-primary);
}
.projects-description {
  max-width: 100ch;
  overflow-wrap: anywhere;
}
@media (max-width: 640px) {
  .projects-filters {
    gap: 12px;
  }
  .projects-filter-tabs {
    width: 100%;
  }
  .projects-filter-tabs button {
    flex: 1;
    padding-inline: 6px;
  }
}
@media (prefers-reduced-motion: reduce) {
  .projects-filter-tabs button {
    transition: none;
  }
}
</style>
