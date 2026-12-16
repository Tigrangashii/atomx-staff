<script setup lang="ts">
const supabase = useSupabaseClient();
const role = ref<"owner" | "manager" | "user">("user");
const hasAssignedProjects = ref(false);
const hasObjectives = ref(false);
const hasLeads = ref(false);
const hasRisks = ref(false);
const settingsOpen = ref(false);

const navigation = computed(() => [
  { label: "Dashboard", icon: "i-lucide-layout-dashboard", to: "/" },
  ...(role.value === "owner"
    ? [
        {
          label: "Menaxhimi",
          icon: "i-lucide-gauge-circle",
          to: "/management",
        },
        { label: "AXI", icon: "i-lucide-sparkles", to: "/assistant" },
      ]
    : []),
  { label: "Hapësira ime", icon: "i-lucide-list-checks", to: "/my-work" },
  ...(role.value === "owner" || hasObjectives.value
    ? [{ label: "Strategjia", icon: "i-lucide-target", to: "/strategy" }]
    : []),
  ...(role.value === "owner" || role.value === "manager"
    ? [{ label: "Stafi", icon: "i-lucide-users", to: "/staff" }]
    : []),
  { label: "Pushimet", icon: "i-lucide-calendar-days", to: "/leaves" },
  { label: "Takimet", icon: "i-lucide-calendar-clock", to: "/meetings" },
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
    ? [
        { label: "Projektet", icon: "i-lucide-folder-kanban", to: "/projects" },
        { label: "Roadmap", icon: "i-lucide-route", to: "/roadmap" },
      ]
    : []),
  ...(role.value === "owner" || role.value === "manager"
    ? [{ label: "Kapaciteti", icon: "i-lucide-gauge", to: "/capacity" }]
    : []),
  ...(role.value === "owner"
    ? [
        { label: "Financat", icon: "i-lucide-wallet", to: "/finance" },
        { label: "Faturat", icon: "i-lucide-receipt", to: "/invoices" },
      ]
    : []),
  ...(role.value === "owner" || hasLeads.value
    ? [{ label: "Shitjet", icon: "i-lucide-handshake", to: "/commercial" }]
    : []),
  ...(role.value === "owner" || hasRisks.value
    ? [{ label: "Rreziqet", icon: "i-lucide-shield-alert", to: "/risks" }]
    : []),
  { label: "Hyrje / Dalje", icon: "i-lucide-clock-3", to: "/attendance" },
]);

// The Director has many pages, so his menu is shorter: a few pages on top and
// the rest in groups that open and close. HR and employees keep the flat list.
type Item = { label: string; icon: string; to: string };
type Group = { key: string; label: string; icon: string; items: Item[] };
const isOwner = computed(() => role.value === "owner");
const OWNER_MENU: (Item | Group)[] = [
  { label: "Dashboard", icon: "i-lucide-layout-dashboard", to: "/" },
  { label: "AXI", icon: "i-lucide-sparkles", to: "/assistant" },
  { label: "Hapësira ime", icon: "i-lucide-list-checks", to: "/my-work" },
  { label: "Takimet", icon: "i-lucide-calendar-clock", to: "/meetings" },
  { label: "Projektet", icon: "i-lucide-folder-kanban", to: "/projects" },
  {
    key: "staff",
    label: "Stafi",
    icon: "i-lucide-users",
    items: [
      { label: "Stafi", icon: "i-lucide-users", to: "/staff" },
      { label: "Pushimet", icon: "i-lucide-calendar-days", to: "/leaves" },
      {
        label: "Kërkesa për pajisje",
        icon: "i-lucide-laptop",
        to: "/equipment",
      },
      {
        label: "Raportet e stafit",
        icon: "i-lucide-clipboard-check",
        to: "/reports/team",
      },
    ],
  },
  {
    key: "money",
    label: "Financat",
    icon: "i-lucide-wallet",
    items: [
      { label: "Financat", icon: "i-lucide-wallet", to: "/finance" },
      { label: "Faturat", icon: "i-lucide-receipt", to: "/invoices" },
    ],
  },
  {
    key: "company",
    label: "Kompania",
    icon: "i-lucide-building-2",
    items: [
      { label: "Menaxhimi", icon: "i-lucide-gauge-circle", to: "/management" },
      { label: "Strategjia", icon: "i-lucide-target", to: "/strategy" },
      { label: "Roadmap", icon: "i-lucide-route", to: "/roadmap" },
      { label: "Kapaciteti", icon: "i-lucide-gauge", to: "/capacity" },
      { label: "Shitjet", icon: "i-lucide-handshake", to: "/commercial" },
      { label: "Rreziqet", icon: "i-lucide-shield-alert", to: "/risks" },
    ],
  },
  { label: "Raport ditor", icon: "i-lucide-clipboard-list", to: "/reports" },
  { label: "Hyrje / Dalje", icon: "i-lucide-clock-3", to: "/attendance" },
];
const isGroup = (entry: Item | Group): entry is Group => "items" in entry;
const menu = computed<(Item | Group)[]>(() =>
  isOwner.value ? OWNER_MENU : navigation.value,
);
const groups = computed<Group[]>(() => menu.value.filter(isGroup));
/** The narrow sidebar has no room for groups: every page is one icon. */
const allItems = computed<Item[]>(() =>
  menu.value.flatMap((entry) => (isGroup(entry) ? entry.items : [entry])),
);

// A group stays as the person left it, and opens by itself for the current page.
const route = useRoute();
const openGroups = ref<Record<string, boolean>>({});
const STORAGE_KEY = "atomx-sidebar-groups";
const inGroup = (group: Group) =>
  group.items.some(
    (item) =>
      route.path === item.to ||
      (item.to !== "/" && route.path.startsWith(`${item.to}/`)),
  );
function revealCurrent() {
  for (const group of groups.value)
    if (inGroup(group)) openGroups.value[group.key] = true;
}
function toggleGroup(key: string) {
  openGroups.value[key] = !openGroups.value[key];
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(openGroups.value));
  } catch {
    // Storage blocked: the choice lasts until the page is reloaded.
  }
}
watch([() => route.path, groups], revealCurrent);
onMounted(() => {
  try {
    openGroups.value = JSON.parse(localStorage.getItem(STORAGE_KEY) || "{}");
  } catch {
    openGroups.value = {};
  }
  revealCurrent();
});

async function loadRole() {
  const { data: authData } = await supabase.auth.getUser();
  if (!authData.user?.id) return;
  const { data } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", authData.user.id)
    .maybeSingle();
  role.value = data?.role || "user";

  if (role.value !== "owner") {
    // HR and employees see Shitjet only when RLS gives them at least one lead.
    const leads = await supabase
      .from("crm_leads")
      .select("id", { count: "exact", head: true });
    hasLeads.value = !leads.error && Boolean(leads.count);
  }

  if (role.value !== "owner") {
    // RLS returns only the objectives this person owns or measures.
    const objectives = await supabase
      .from("objectives")
      .select("id", { count: "exact", head: true });
    hasObjectives.value = !objectives.error && Boolean(objectives.count);
    // RLS returns only the risks assigned to this person.
    const risks = await supabase
      .from("risks")
      .select("id", { count: "exact", head: true });
    hasRisks.value = !risks.error && Boolean(risks.count);
  }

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
      <nav class="grid min-w-0 grid-cols-1 gap-1" aria-label="Navigimi kryesor">
        <template
          v-for="entry in collapsed ? allItems : menu"
          :key="isGroup(entry) ? entry.key : entry.to"
        >
          <template v-if="isGroup(entry)">
            <button
              type="button"
              class="atomx-sidebar-link flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-sm transition-colors"
              :aria-expanded="Boolean(openGroups[entry.key])"
              @click="toggleGroup(entry.key)"
            >
              <UIcon :name="entry.icon" class="size-5 shrink-0" />
              <span class="flex-1 text-left">{{ entry.label }}</span>
              <UIcon
                :name="
                  openGroups[entry.key]
                    ? 'i-lucide-chevron-up'
                    : 'i-lucide-chevron-down'
                "
                class="size-4"
              />
            </button>
            <div
              v-if="openGroups[entry.key]"
              class="atomx-sidebar-settings ml-3 grid min-w-0 grid-cols-1 gap-1 border-l pl-2"
            >
              <NuxtLink
                v-for="item in entry.items"
                :key="item.to"
                :to="item.to"
                class="atomx-sidebar-link flex items-center gap-2 rounded-lg px-2 py-2 text-sm transition-colors"
                active-class="atomx-sidebar-link-active"
                :data-active="$route.path === item.to"
              >
                <UIcon :name="item.icon" class="size-5 shrink-0" />
                <span class="truncate">{{ item.label }}</span>
              </NuxtLink>
            </div>
          </template>
          <NuxtLink
            v-else
            :to="entry.to"
            class="atomx-sidebar-link flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm transition-colors"
            active-class="atomx-sidebar-link-active"
            :data-active="$route.path === entry.to"
            :aria-label="collapsed ? entry.label : undefined"
          >
            <UIcon :name="entry.icon" class="size-5 shrink-0" />
            <span v-if="!collapsed" class="truncate">{{ entry.label }}</span>
          </NuxtLink>
        </template>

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
