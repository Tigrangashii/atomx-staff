<script setup lang="ts">
import { readAllRows } from "~~/shared/utils/read-all-rows";
import {
  staffPhotoMaxBytes,
  staffPhotoSource,
} from "~~/shared/utils/staff-photo";
type StaffMember = {
  id: string;
  full_name: string;
  email: string | null;
  role: "owner" | "manager" | "user";
  position: string | null;
  phone: string | null;
  contract_date: string | null;
  annual_leave_days: number;
  is_active: boolean;
  avatar_url: string | null;
};

definePageMeta({ middleware: ["auth", "permissions"] });

const supabase = useSupabaseClient();
const user = useSupabaseUser();
const currentUserId = ref("");
const role = ref<"owner" | "manager" | "user">("user");
const staff = ref<StaffMember[]>([]);
const loading = ref(true);
const saving = ref(false);
const modalOpen = ref(false);
const editingId = ref<string | null>(null);
const deleteModalOpen = ref(false);
const memberToDelete = ref<StaffMember | null>(null);
const deleting = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
const searchTerm = ref("");
const statusFilter = ref("all");
const roleFilter = ref("all");
const selectedPhoto = ref<File | null>(null);
const photoPreview = ref("");
function clearPhoto() {
  selectedPhoto.value = null;
  if (photoPreview.value.startsWith("blob:"))
    URL.revokeObjectURL(photoPreview.value);
  photoPreview.value = "";
}
function choosePhoto(event: Event) {
  const input = event.target as HTMLInputElement;
  const file = input.files?.[0];
  if (!file) return;
  if (
    !["image/jpeg", "image/png", "image/webp"].includes(file.type) ||
    file.size > staffPhotoMaxBytes
  ) {
    errorMessage.value = "Zgjidh fotografi JPG, PNG ose WebP, deri në 2MB.";
    input.value = "";
    return;
  }
  clearPhoto();
  selectedPhoto.value = file;
  photoPreview.value = URL.createObjectURL(file);
}

const form = reactive({
  fullName: "",
  email: "",
  role: "user" as StaffMember["role"],
  position: "",
  phone: "",
  contractDate: "",
  annualLeaveDays: 20,
});

const roles = [
  { label: "Punëtor", value: "user" },
  { label: "HR", value: "manager" },
  { label: "Drejtor", value: "owner" },
];

const filteredStaff = computed(() => {
  const search = searchTerm.value.trim().toLocaleLowerCase("sq-AL");
  return staff.value.filter(
    (member) =>
      (statusFilter.value === "all" ||
        member.is_active === (statusFilter.value === "active")) &&
      (roleFilter.value === "all" || member.role === roleFilter.value) &&
      (!search ||
        [member.full_name, member.email, member.position]
          .filter(Boolean)
          .join(" ")
          .toLocaleLowerCase("sq-AL")
          .includes(search)),
  );
});
const hasFilters = computed(
  () =>
    Boolean(searchTerm.value.trim()) ||
    statusFilter.value !== "all" ||
    roleFilter.value !== "all",
);
const { page, pageRows } = useHrPagination(filteredStaff);
function clearFilters() {
  searchTerm.value = "";
  statusFilter.value = "all";
  roleFilter.value = "all";
}

let loadVersion = 0;
onBeforeUnmount(() => {
  ++loadVersion;
  clearPhoto();
});
async function loadStaff() {
  const version = ++loadVersion;
  loading.value = true;
  errorMessage.value = "";
  try {
    const [{ data: authData, error: authError }, rows] = await Promise.all([
      supabase.auth.getUser(),
      readAllRows<StaffMember>((from, to) =>
        supabase
          .from("profiles")
          .select(
            "id, full_name, email, role, position, phone, contract_date, annual_leave_days, is_active, avatar_url",
          )
          .order("full_name")
          .order("id")
          .range(from, to),
      ),
    ]);
    if (version !== loadVersion) return;
    if (authError || !authData.user?.id)
      throw new Error("Sesioni ka skaduar. Kyçu përsëri.");
    currentUserId.value = authData.user.id;
    staff.value = rows;
    role.value =
      rows.find((member) => member.id === currentUserId.value)?.role || "user";
  } catch (error: any) {
    if (version === loadVersion)
      errorMessage.value = error.message || "Stafi nuk u ngarkua.";
  } finally {
    if (version === loadVersion) loading.value = false;
  }
}

function openCreateModal() {
  clearPhoto();
  editingId.value = null;
  Object.assign(form, {
    fullName: "",
    email: "",
    role: "user",
    position: "",
    phone: "",
    contractDate: "",
    annualLeaveDays: 20,
  });
  errorMessage.value = "";
  modalOpen.value = true;
}

function openEditModal(member: StaffMember) {
  clearPhoto();
  photoPreview.value = staffPhotoSource(member.id, member.avatar_url) || "";
  editingId.value = member.id;
  Object.assign(form, {
    fullName: member.full_name,
    email: member.email || "",
    role: member.role,
    position: member.position || "",
    phone: member.phone || "",
    contractDate: member.contract_date || "",
    annualLeaveDays: member.annual_leave_days ?? 20,
  });
  errorMessage.value = "";
  modalOpen.value = true;
}

async function inviteStaff() {
  if (saving.value) return;
  errorMessage.value = "";
  successMessage.value = "";

  if (!form.fullName.trim() || !form.email.trim()) {
    errorMessage.value = "Plotëso emrin dhe email-in.";
    return;
  }

  saving.value = true;
  const wasEditing = Boolean(editingId.value);
  try {
    let memberId = editingId.value;
    if (editingId.value) {
      const { error } = await supabase
        .from("profiles")
        .update({
          full_name: form.fullName.trim(),
          role: form.role,
          position: form.position.trim() || null,
          phone: form.phone.trim() || null,
          contract_date: form.contractDate || null,
          annual_leave_days: Math.max(
            0,
            Math.min(365, Number(form.annualLeaveDays) || 0),
          ),
        })
        .eq("id", editingId.value);
      if (error) throw error;
    } else {
      const result = await $fetch<{ userId: string }>("/api/staff/invite", {
        method: "POST",
        body: form,
      });
      memberId = result.userId;
      // If photo upload fails, retry only the edit/photo, never send another invitation.
      editingId.value = memberId;
    }
    if (selectedPhoto.value && memberId) {
      const payload = new FormData();
      payload.append("photo", selectedPhoto.value);
      try {
        await $fetch(`/api/staff/${memberId}/photo`, {
          method: "POST",
          body: payload,
        });
      } catch (photoError: any) {
        errorMessage.value = `Të dhënat e stafit u ruajtën, por fotografia jo. ${photoError?.data?.message || "Provo përsëri me Ruaj ndryshimet."}`;
        await loadStaff();
        // loadStaff clears its error; retain the partial-success warning in this modal.
        errorMessage.value = `Të dhënat e stafit u ruajtën, por fotografia jo. ${photoError?.data?.message || "Provo përsëri me Ruaj ndryshimet."}`;
        return;
      }
    }
    clearPhoto();
    modalOpen.value = false;
    successMessage.value = wasEditing
      ? "Të dhënat u përditësuan me sukses."
      : "Ftesa u dërgua me sukses.";
    await loadStaff();
  } catch (error: any) {
    errorMessage.value = error?.data?.statusMessage || "Ftesa dështoi.";
  } finally {
    saving.value = false;
  }
}

async function deleteStaff(member: StaffMember) {
  memberToDelete.value = member;
  deleteModalOpen.value = true;
}

function canDelete(member: StaffMember) {
  if (!currentUserId.value || member.id === currentUserId.value) return false;
  return (
    role.value === "owner" ||
    (role.value === "manager" && member.role === "user")
  );
}

async function confirmDeleteStaff() {
  if (!memberToDelete.value) return;
  errorMessage.value = "";
  deleting.value = true;
  try {
    await $fetch(`/api/staff/${memberToDelete.value.id}`, { method: "DELETE" });
    deleteModalOpen.value = false;
    successMessage.value = "Anëtari u fshi me sukses.";
    await loadStaff();
  } catch (error: any) {
    errorMessage.value = error?.data?.statusMessage || "Fshirja dështoi.";
  } finally {
    deleting.value = false;
  }
}

function roleLabel(role: StaffMember["role"]) {
  return { owner: "Drejtor", manager: "HR", user: "Punëtor" }[role];
}
function staffActions(member: StaffMember) {
  return [
    {
      label: "Edito të dhënat",
      icon: "i-lucide-pencil",
      onSelect: () => openEditModal(member),
    },
    ...(canDelete(member)
      ? [
          {
            label: "Fshi anëtarin",
            icon: "i-lucide-trash-2",
            color: "error" as const,
            onSelect: () => deleteStaff(member),
          },
        ]
      : []),
  ];
}

onMounted(loadStaff);
</script>

<template>
  <section class="hr-page staff-page space-y-5">
    <HrPageHeader
      title="Stafi"
      description="Anëtarët e ekipit, rolet dhe të dhënat e punës në një vend."
      icon="i-lucide-users-round"
    >
      <UButton
        label="Shto staf"
        icon="i-lucide-plus"
        class="cursor-pointer"
        @click="openCreateModal"
      />
    </HrPageHeader>

    <UAlert
      v-if="successMessage"
      color="success"
      variant="subtle"
      :description="successMessage"
    />
    <UAlert
      v-if="errorMessage"
      color="error"
      variant="subtle"
      title="Gabim"
      :description="errorMessage"
    />

    <div
      class="hr-filter-panel flex flex-wrap items-center gap-3 border border-default bg-default p-3 sm:p-4"
    >
      <UInput
        v-model="searchTerm"
        icon="i-lucide-search"
        placeholder="Kërko sipas emrit, email-it ose pozitës..."
        aria-label="Kërko staf"
        class="w-full sm:min-w-64 sm:flex-1"
      />
      <div class="grid w-full grid-cols-2 gap-3 sm:w-auto">
        <USelect
          v-model="roleFilter"
          :items="[{ label: 'Të gjitha rolet', value: 'all' }, ...roles]"
          aria-label="Filtro stafin sipas rolit"
          class="w-full sm:w-44"
        />
        <USelect
          v-model="statusFilter"
          :items="[
            { label: 'Të gjitha statuset', value: 'all' },
            { label: 'Aktiv', value: 'active' },
            { label: 'Joaktiv', value: 'inactive' },
          ]"
          aria-label="Filtro stafin sipas statusit"
          class="w-full sm:w-44"
        />
      </div>
    </div>

    <UCard class="hr-card">
      <template #header>
        <div class="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h3 class="font-semibold text-highlighted">Anëtarët e ekipit</h3>
            <p class="mt-1 text-xs text-muted" aria-live="polite">
              {{
                loading
                  ? "Duke ngarkuar stafin..."
                  : `${filteredStaff.length} anëtarë sipas filtrave të zgjedhur.`
              }}
            </p>
          </div>
          <UButton
            v-if="hasFilters"
            label="Pastro filtrat"
            icon="i-lucide-filter-x"
            variant="ghost"
            color="neutral"
            size="sm"
            @click="clearFilters"
          />
          <span v-else class="flex items-center gap-2 text-xs text-muted"
            ><UIcon
              name="i-lucide-contact-round"
              class="size-4 text-primary"
            />AtomX Solutions</span
          >
        </div>
      </template>
      <div
        v-if="loading"
        class="space-y-3"
        aria-label="Duke ngarkuar stafin"
        aria-busy="true"
      >
        <USkeleton v-for="item in 5" :key="item" class="h-12 w-full" />
      </div>
      <div v-else-if="!filteredStaff.length">
        <HrEmptyState
          :title="
            hasFilters
              ? 'Nuk u gjet asnjë anëtar'
              : 'Ende pa staf të regjistruar'
          "
          :description="
            hasFilters
              ? 'Provo një kërkim tjetër ose pastro filtrat e rolit dhe statusit.'
              : 'Anëtarët e ekipit do të shfaqen këtu.'
          "
          icon="i-lucide-users-round"
        />
      </div>
      <div v-else>
        <p class="mb-3 flex items-center gap-2 text-xs text-muted sm:hidden">
          <UIcon
            name="i-lucide-move-horizontal"
            class="size-4 shrink-0"
          />Rrëshqit tabelën për të parë të gjitha të dhënat.
        </p>
        <div
          class="hr-table-wrap"
          role="region"
          aria-label="Tabela e stafit"
          tabindex="0"
        >
          <table
            class="hr-data-table staff-table w-full min-w-[1180px] text-left text-sm"
            aria-label="Lista e stafit"
          >
            <caption class="sr-only">
              Anëtarët e stafit me email, pozitë, ditët e pushimit vjetor, rol,
              status dhe veprime.
            </caption>
            <thead class="text-xs uppercase">
              <tr>
                <th scope="col" class="w-60 px-4 py-3">Emri</th>
                <th scope="col" class="w-72 px-4 py-3">Email</th>
                <th scope="col" class="px-4 py-3">Pozita</th>
                <th scope="col" class="w-36 px-4 py-3">Pushimi vjetor</th>
                <th scope="col" class="w-28 px-4 py-3">Roli</th>
                <th scope="col" class="w-28 px-4 py-3">Statusi</th>
                <th scope="col" class="w-20 px-4 py-3 text-center">Veprime</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="member in pageRows" :key="member.id">
                <td class="px-4 py-4 font-medium text-highlighted">
                  <div class="flex items-center gap-2">
                    <HrPerson
                      :name="member.full_name || 'Pa emër'"
                      :employee-id="member.id"
                      :photo="member.avatar_url"
                    /><span
                      v-if="member.id === currentUserId"
                      class="staff-self-badge"
                      >Ti</span
                    >
                  </div>
                </td>
                <td class="px-4 py-4 text-muted">
                  <span class="staff-email">{{ member.email || "—" }}</span>
                </td>
                <td class="px-4 py-4 text-muted">
                  <p class="staff-position leading-6">
                    {{ member.position || "—" }}
                  </p>
                </td>
                <td class="px-4 py-4 text-muted">
                  <span class="staff-leave"
                    ><UIcon
                      name="i-lucide-calendar-days"
                      class="size-4 text-muted"
                    /><strong
                      class="font-semibold tabular-nums text-highlighted"
                      >{{ member.annual_leave_days }}</strong
                    ><span>ditë</span></span
                  >
                </td>
                <td class="px-4 py-4">
                  <UBadge
                    :color="
                      member.role === 'owner'
                        ? 'primary'
                        : member.role === 'manager'
                          ? 'info'
                          : 'neutral'
                    "
                    variant="subtle"
                    >{{ roleLabel(member.role) }}</UBadge
                  >
                </td>
                <td class="px-4 py-4">
                  <UBadge
                    :color="member.is_active ? 'success' : 'neutral'"
                    variant="subtle"
                    :icon="
                      member.is_active
                        ? 'i-lucide-circle-check'
                        : 'i-lucide-circle-pause'
                    "
                    class="gap-1.5"
                    >{{ member.is_active ? "Aktiv" : "Joaktiv" }}</UBadge
                  >
                </td>
                <td class="px-4 py-4 text-center">
                  <UDropdownMenu
                    :items="staffActions(member)"
                    :content="{ align: 'end' }"
                    :ui="{ content: 'w-48' }"
                  >
                    <UButton
                      size="sm"
                      icon="i-lucide-ellipsis-vertical"
                      color="neutral"
                      variant="ghost"
                      class="size-8 cursor-pointer justify-center rounded-full border border-default"
                      :aria-label="`Veprime për ${member.full_name || 'anëtarin'}`"
                    />
                  </UDropdownMenu>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
      <template v-if="!loading" #footer
        ><HrTableFooter
          v-model:page="page"
          :total="filteredStaff.length"
          :printing="false"
      /></template>
    </UCard>

    <UModal
      v-model:open="modalOpen"
      :title="editingId ? 'Edito anëtarin e stafit' : 'Shto anëtar të stafit'"
      :description="
        editingId
          ? 'Përditëso të dhënat e anëtarit.'
          : 'Do t\'i dërgohet një ftesë në email.'
      "
    >
      <template #body>
        <form class="space-y-4" @submit.prevent="inviteStaff">
          <UAlert
            v-if="errorMessage"
            color="error"
            variant="subtle"
            :description="errorMessage"
          />
          <UFormField
            label="Fotografia e stafit"
            description="Opsionale · JPG, PNG ose WebP · maksimumi 2MB"
          >
            <div class="flex items-center gap-4">
              <img
                v-if="photoPreview"
                :src="photoPreview"
                alt="Paraqitja e fotografisë së stafit"
                class="size-16 rounded-full object-cover"
              />
              <HrAvatar v-else :name="form.fullName || 'Stafi'" :size="64" />
              <input
                type="file"
                accept="image/jpeg,image/png,image/webp"
                aria-label="Zgjidh fotografinë e stafit"
                class="min-w-0 text-sm"
                :disabled="saving"
                @change="choosePhoto"
              />
            </div>
          </UFormField>
          <UFormField label="Emri i plotë" required
            ><UInput
              v-model="form.fullName"
              placeholder="p.sh. Arben Krasniqi"
              class="w-full"
          /></UFormField>
          <UFormField label="Email" required
            ><UInput
              v-model="form.email"
              type="email"
              placeholder="arben@example.com"
              class="w-full"
          /></UFormField>
          <UFormField label="Roli"
            ><USelect v-model="form.role" :items="roles" class="w-full"
          /></UFormField>
          <UFormField label="Pozita"
            ><UInput
              v-model="form.position"
              placeholder="p.sh. Inxhinier"
              class="w-full"
          /></UFormField>
          <UFormField label="Telefoni"
            ><UInput v-model="form.phone" placeholder="+383 ..." class="w-full"
          /></UFormField>
          <div class="grid gap-4 sm:grid-cols-2">
            <UFormField label="Data e nënshkrimit të kontratës"
              ><UInput
                v-model="form.contractDate"
                type="date"
                class="w-full" /></UFormField
            ><UFormField label="Ditët e pushimit vjetor"
              ><UInput
                v-model="form.annualLeaveDays"
                type="number"
                min="0"
                max="365"
                class="w-full"
            /></UFormField>
          </div>
          <div class="flex justify-end gap-3 pt-3">
            <UButton
              color="neutral"
              variant="ghost"
              label="Anulo"
              type="button"
              @click="modalOpen = false"
            /><UButton
              type="submit"
              :label="editingId ? 'Ruaj ndryshimet' : 'Dërgo ftesën'"
              :loading="saving"
            />
          </div>
        </form>
      </template>
    </UModal>

    <UModal
      v-model:open="deleteModalOpen"
      title="Konfirmo fshirjen"
      :ui="{ content: 'max-w-md' }"
    >
      <template #body>
        <div class="space-y-5">
          <p class="text-sm text-muted">
            A je i sigurt që dëshiron ta fshish
            <strong class="text-highlighted">{{
              memberToDelete?.full_name
            }}</strong
            >? Kjo llogari dhe të dhënat e lidhura me të do të fshihen
            përgjithmonë.
          </p>
          <div class="flex justify-end gap-3">
            <UButton
              color="neutral"
              variant="ghost"
              label="Anulo"
              @click="deleteModalOpen = false"
            /><UButton
              color="error"
              label="Po, fshije"
              icon="i-lucide-trash-2"
              :loading="deleting"
              @click="confirmDeleteStaff"
            />
          </div>
        </div>
      </template>
    </UModal>
  </section>
</template>

<style scoped>
.staff-table {
  table-layout: fixed;
}
.staff-email,
.staff-position {
  overflow-wrap: anywhere;
}
.staff-self-badge {
  padding: 2px 6px;
  border: 1px solid var(--border);
  border-radius: 5px;
  background: var(--background);
  color: var(--muted);
  font-size: 10px;
  font-weight: 500;
}
.staff-leave {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  padding: 6px 9px;
  border-radius: 8px;
  background: var(--background);
  font-size: 12px;
  white-space: nowrap;
}
.staff-page :deep(.hr-person-avatar) {
  width: 36px;
  height: 36px;
  border-radius: 11px;
}
.staff-page :deep(.hr-person-avatar + span) {
  overflow-wrap: anywhere;
  line-height: 1.6;
}
.hr-table-wrap:focus-visible {
  outline: 2px solid var(--ui-primary);
  outline-offset: 3px;
}
</style>
