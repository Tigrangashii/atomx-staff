<script setup lang="ts">
const supabase = useSupabaseClient();
const role = ref<"owner" | "manager" | "user">("user");
const hasAssignedProjects = ref(false);
const settingsOpen = ref(false);

const navigation = computed(() => [
  { label: "Dashboard", icon: "i-lucide-layout-dashboard", to: "/" },
  ...(role.value === "owner" || role.value === "manager"
    ? [{ label: "Stafi", icon: "i-lucide-users", to: "/staff" }]
    : []),
  { label: "Pushimet", icon: "i-lucide-calendar-days", to: "/leaves" },
  { label: "Kërkesa për pajisje", icon: "i-lucide-laptop", to: "/equipment" },
  { label: "Raport ditor", icon: "i-lucide-clipboard-list", to: "/reports" },
  ...(role.value === "owner" || role.value === "manager"
    ? [
        {
          label: "Raportet e stafit",
          icon: "i-lucide-clipboard-check",
          to: "/reports/team",
        },
      ]
    : []),
  ...(role.value === "owner" ||
  role.value === "manager" ||
  hasAssignedProjects.value
    ? [{ label: "Projektet", icon: "i-lucide-folder-kanban", to: "/projects" }]
    : []),
  { label: "Hyrje / Dalje", icon: "i-lucide-clock-3", to: "/attendance" },
]);

async function loadRole() {
  const { data: authData } = await supabase.auth.getUser();
  if (!authData.user?.id) return;
  const { data } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", authData.user.id)
    .maybeSingle();
  role.value = data?.role || "user";

  if (role.value === "user") {
    const { count } = await supabase
      .from("project_assignments")
      .select("project_id", { count: "exact", head: true })
      .eq("user_id", authData.user.id);
    hasAssignedProjects.value = Boolean(count);
  }
}

async function logout() {
  await supabase.auth.signOut();
  await navigateTo("/login");
}

onMounted(loadRole);
</script>

<template>
  <UDashboardSidebar
    collapsible
    :ui="{
      root: 'atomx-sidebar border-r',
      content: 'atomx-sidebar',
      header: 'p-4',
      body: 'p-3',
      footer: 'atomx-sidebar-footer p-3 border-t',
    }"
  >
    <template #header="{ collapsed }">
      <div class="flex items-center gap-3 overflow-hidden">
        <img
          class="shrink-0 object-contain"
          :class="collapsed ? 'size-10' : 'h-12 w-16'"
          src="/images/Logo_ATOMX_Staff.png"
          alt="AtomX Staff"
          width="1536"
          height="1024"
        />
        <div v-if="!collapsed" class="min-w-0">
          <strong class="atomx-sidebar-title block truncate text-sm"
            >AtomX Staff</strong
          >
          <span class="atomx-sidebar-subtitle block truncate text-xs"
            >AtomX Solutions SH.P.K</span
          >
        </div>
      </div>
    </template>

    <template #default="{ collapsed }">
      <nav class="grid gap-1" aria-label="Navigimi kryesor">
        <NuxtLink
          v-for="item in navigation"
          :key="item.to"
          :to="item.to"
          class="atomx-sidebar-link flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm transition-colors"
          active-class="atomx-sidebar-link-active"
          :data-active="$route.path === item.to"
        >
          <UIcon :name="item.icon" class="size-5 shrink-0" />
          <span v-if="!collapsed" class="truncate">{{ item.label }}</span>
        </NuxtLink>

        <button
          type="button"
          class="atomx-sidebar-link flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-sm transition-colors"
          :aria-expanded="settingsOpen"
          @click="settingsOpen = !settingsOpen"
        >
          <UIcon name="i-lucide-settings" class="size-5 shrink-0" />
          <span v-if="!collapsed" class="flex-1 text-left">Settings</span>
          <UIcon
            v-if="!collapsed"
            :name="
              settingsOpen ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
            "
            class="size-4"
          />
        </button>

        <div
          v-if="settingsOpen && !collapsed"
          class="atomx-sidebar-settings ml-4 grid gap-1 border-l pl-3"
        >
          <NuxtLink
            to="/settings?tab=profile"
            class="atomx-sidebar-link flex items-center gap-3 rounded-lg px-3 py-2 text-sm transition-colors"
            :class="{
              'atomx-sidebar-link-active': $route.query.tab !== 'company',
            }"
          >
            <UIcon name="i-lucide-user-round" class="size-5 shrink-0" />
            <span>Profile</span>
          </NuxtLink>
          <NuxtLink
            to="/settings?tab=company"
            class="atomx-sidebar-link flex items-center gap-3 rounded-lg px-3 py-2 text-sm transition-colors"
            :class="{
              'atomx-sidebar-link-active': $route.query.tab === 'company',
            }"
          >
            <UIcon name="i-lucide-building-2" class="size-5 shrink-0" />
            <span>Company</span>
          </NuxtLink>
        </div>
      </nav>
    </template>

    <template #footer="{ collapsed }">
      <UButton
        color="error"
        variant="solid"
        icon="i-lucide-log-out"
        :block="!collapsed"
        :square="collapsed"
        class="justify-start cursor-pointer"
        @click="logout"
      >
        <template v-if="!collapsed">Çkyçu</template>
      </UButton>
    </template>
  </UDashboardSidebar>
</template>

<style>
/* Shared by the desktop sidebar and its teleported mobile menu. */
.atomx-sidebar {
  --sidebar-text: #24344a;
  --sidebar-muted: #5b6b82;
  --sidebar-line: #dfe5ed;
  --sidebar-hover: #e9eef5;
  --sidebar-footer: #eef1f6;
  --sidebar-active-bg: #e8effb;
  --sidebar-active-text: #1d4d9b;
  --sidebar-accent: #2457d6;
  background: #f3f5f8;
  border-color: var(--sidebar-line);
}

.atomx-sidebar .atomx-sidebar-title {
  color: var(--sidebar-text);
}

.atomx-sidebar .atomx-sidebar-subtitle {
  color: var(--sidebar-muted);
}

.atomx-sidebar .atomx-sidebar-link {
  color: var(--sidebar-text);
}

.atomx-sidebar .atomx-sidebar-link:hover,
.atomx-sidebar .atomx-sidebar-link[aria-expanded="true"] {
  background: var(--sidebar-hover);
}

.atomx-sidebar .atomx-sidebar-link-active,
.atomx-sidebar .atomx-sidebar-link[data-active="true"] {
  color: var(--sidebar-active-text);
  font-weight: 600;
  background: var(--sidebar-active-bg);
  box-shadow: inset 3px 0 var(--sidebar-accent);
}

.atomx-sidebar .atomx-sidebar-link:focus-visible {
  outline: 2px solid var(--sidebar-accent);
  outline-offset: 2px;
}

.atomx-sidebar .atomx-sidebar-settings,
.atomx-sidebar .atomx-sidebar-footer {
  border-color: var(--sidebar-line);
}

.atomx-sidebar .atomx-sidebar-footer {
  background: var(--sidebar-footer);
}

.dark .atomx-sidebar {
  --sidebar-text: #e2e8f0;
  --sidebar-muted: #a4b2c5;
  --sidebar-line: #293548;
  --sidebar-hover: #202d40;
  --sidebar-footer: #141f30;
  --sidebar-active-bg: #20395e;
  --sidebar-active-text: #cee2ff;
  --sidebar-accent: #5aa4ff;
  background: #172234;
}
</style>
