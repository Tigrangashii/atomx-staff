<script setup lang="ts">
import type { HrCase } from "~~/shared/types/hr";
import { ownReports } from "~~/shared/utils/personal-reports";
import type { ReportDraft } from "~~/shared/utils/workspace";
type ProjectStatus = "completed" | "in_progress" | "waiting" | "blocked";
type Project = { id: string; name: string };
type DailyReport = {
  id: string;
  report_date: string;
};

definePageMeta({ middleware: ["auth"] });

const supabase = useSupabaseClient();
const workflow = useHrWorkflow();
const workflowCases = ref<HrCase[]>([]);
const returnedReports = computed(() =>
  ownReports(workflowCases.value, workflow.config.value.actorId).filter(
    (item) => item.state === "returned",
  ),
);
const currentUserId = ref("");
const todaysReport = ref<DailyReport | null>(null);
const submissionStatusReady = ref(false);
const lastSubmittedDate = ref("");
const projects = ref<Project[]>([]);
const profileName = ref("");
const loading = ref(true);
const saving = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const todayDate = formatLocalDate();

const form = reactive({
  reportDate: todayDate,
  projectName: "",
  otherProjectName: "",
  todayWork: "",
  completedTasks: "",
  problems: "",
  hoursWorked: "",
  projectStatus: "in_progress" as ProjectStatus,
  tomorrowPlan: "",
});
const statuses = [
  { label: "Completed", value: "completed" },
  { label: "In Progress", value: "in_progress" },
  { label: "Waiting", value: "waiting" },
  { label: "Blocked", value: "blocked" },
];
const projectItems = computed(() => [
  ...projects.value.map((project) => ({
    label: project.name,
    value: project.name,
  })),
  { label: "Tjeter", value: "Tjeter" },
]);
const isOtherProject = computed(() => form.projectName === "Tjeter");
const hasSubmittedReport = computed(
  () =>
    Boolean(form.reportDate) &&
    (lastSubmittedDate.value === form.reportDate ||
      todaysReport.value?.report_date === form.reportDate ||
      ownReports(workflowCases.value, currentUserId.value).some(
        (item) => item.details.report_date === form.reportDate,
      )),
);
const reportFormDisabled = computed(
  () =>
    loading.value ||
    saving.value ||
    !submissionStatusReady.value ||
    hasSubmittedReport.value,
);

watch(
  () => form.projectName,
  (projectName) => {
    if (projectName !== "Tjeter") form.otherProjectName = "";
  },
);

// What is typed is kept on this device until the report is sent, so it can be
// filled in bit by bit during the day. One draft per signed-in person.
const TEXT_FIELDS = [
  "projectName",
  "otherProjectName",
  "todayWork",
  "completedTasks",
  "problems",
  "hoursWorked",
  "tomorrowPlan",
] as const;
const draftSavedAt = ref("");
const draftKey = () => `atomx-daily-draft:${currentUserId.value}`;
const hasText = () =>
  TEXT_FIELDS.some((key) => String(form[key] ?? "").trim() !== "");
let draftRestored = false;
function restoreDraft() {
  if (draftRestored || !currentUserId.value) return;
  draftRestored = true;
  try {
    const saved = JSON.parse(localStorage.getItem(draftKey()) || "null");
    if (!saved?.form) return;
    Object.assign(form, saved.form);
    draftSavedAt.value = saved.savedAt || "";
    // Already sent from somewhere else: the old draft is no longer needed.
    if (hasSubmittedReport.value) clearDraft();
  } catch {
    // Storage blocked or damaged: start with an empty form.
  }
}
function saveDraft() {
  if (!draftRestored) return;
  try {
    if (!hasText()) {
      localStorage.removeItem(draftKey());
      draftSavedAt.value = "";
      return;
    }
    const savedAt = new Date().toLocaleTimeString("sq-AL", {
      hour: "2-digit",
      minute: "2-digit",
      hour12: false,
    });
    localStorage.setItem(draftKey(), JSON.stringify({ savedAt, form }));
    draftSavedAt.value = savedAt;
  } catch {
    draftSavedAt.value = "";
  }
}
function clearDraft() {
  Object.assign(form, {
    reportDate: todayDate,
    projectName: "",
    otherProjectName: "",
    todayWork: "",
    completedTasks: "",
    problems: "",
    hoursWorked: "",
    projectStatus: "in_progress",
    tomorrowPlan: "",
  });
  draftSavedAt.value = "";
  try {
    localStorage.removeItem(draftKey());
  } catch {
    // Nothing stored to remove.
  }
}
watch(form, saveDraft, { deep: true });

// Draft prepared from today's tasks on "Hapësira ime"; the employee still
// reviews it, adds the hours and submits it.
const draft = useState<ReportDraft | null>("atomx-report-draft", () => null);
watch(loading, (busy) => {
  if (busy || !draft.value || !submissionStatusReady.value) return;
  const { projectName, ...fields } = draft.value;
  draft.value = null;
  if (hasSubmittedReport.value) return;
  const known = projects.value.some((p) => p.name === projectName);
  // Never overwrite what the person already typed.
  for (const [key, value] of Object.entries(fields))
    if (!String(form[key as keyof typeof form] ?? "").trim())
      Object.assign(form, { [key]: value });
  if (!form.projectName) {
    form.projectName = known ? projectName : "Tjeter";
    if (!known) nextTick(() => (form.otherProjectName = projectName));
  }
  successMessage.value =
    "Raporti u përgatit nga detyrat. Kontrolloje, shto orët dhe dërgoje.";
});

function formatLocalDate(date = new Date()) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

let loadVersion = 0;
onBeforeUnmount(() => {
  ++loadVersion;
});
async function load() {
  const version = ++loadVersion;
  loading.value = true;
  errorMessage.value = "";
  submissionStatusReady.value = false;
  try {
    const { data: authData, error: authError } = await supabase.auth.getUser();
    if (authError || !authData.user?.id)
      throw new Error("Sesioni ka skaduar. Kyçu përsëri.");
    const authUser = authData.user;
    const [, rows, profile, projectResult, submittedResult] = await Promise.all(
      [
        workflow.init(),
        workflow.cases("report", true),
        (async () => {
          const { data: profileById, error: profileByIdError } = await supabase
            .from("profiles")
            .select("id, role, full_name, email")
            .eq("id", authUser.id)
            .maybeSingle();
          const { data: profileByEmail } =
            !profileById && authUser.email
              ? await supabase
                  .from("profiles")
                  .select("id, role, full_name, email")
                  .eq("email", authUser.email)
                  .maybeSingle()
              : { data: null };
          const profile = profileById || profileByEmail;
          if (!profile && profileByIdError) throw profileByIdError;
          return profile;
        })(),
        supabase
          .from("projects")
          .select("id, name")
          .eq("is_active", true)
          .order("name"),
        supabase
          .from("daily_reports")
          .select("id, report_date")
          .eq("employee_id", authUser.id)
          .eq("report_date", todayDate)
          .maybeSingle(),
      ],
    );
    if (version !== loadVersion) return;
    const { data: projectData, error: projectError } = projectResult;
    if (submittedResult.error) throw submittedResult.error;
    if (projectError) {
      throw new Error(
        projectError.message.includes(
          'relation "public.projects" does not exist',
        )
          ? "Tabela e projekteve nuk ekziston. Ekzekuto supabase/projects_migration.sql në Supabase SQL Editor."
          : projectError.message,
      );
    }
    currentUserId.value = authUser.id;
    workflowCases.value = rows;
    profileName.value =
      profile?.full_name?.trim() ||
      authUser.user_metadata?.full_name?.trim() ||
      authUser.email?.split("@")[0] ||
      "Përdorues";
    projects.value = (projectData || []) as Project[];
    todaysReport.value = (submittedResult.data || null) as DailyReport | null;
    submissionStatusReady.value = true;
    restoreDraft();
  } catch (error: any) {
    if (version === loadVersion)
      errorMessage.value =
        error.data?.message ||
        error.message ||
        "Raportet nuk u ngarkuan. Provo përsëri.";
  } finally {
    if (version === loadVersion) loading.value = false;
  }
}

async function submitReport() {
  if (reportFormDisabled.value) return;
  errorMessage.value = "";
  successMessage.value = "";
  if (
    !form.reportDate ||
    !form.projectName ||
    (isOtherProject.value && !form.otherProjectName.trim()) ||
    !form.todayWork ||
    !form.completedTasks ||
    !form.tomorrowPlan
  ) {
    errorMessage.value = "Plotëso fushat e detyrueshme.";
    return;
  }
  saving.value = true;
  try {
    const { data: authData } = await supabase.auth.getUser();
    const currentUser = authData.user;
    if (!currentUser?.id) {
      errorMessage.value = "Sesioni ka skaduar. Kyçu përsëri në aplikacion.";
      return;
    }
    currentUserId.value = currentUser.id;

    const { data: existingReport, error: existingReportError } = await supabase
      .from("daily_reports")
      .select("id")
      .eq("employee_id", currentUserId.value)
      .eq("report_date", form.reportDate)
      .maybeSingle();
    if (existingReportError) {
      errorMessage.value = existingReportError.message;
      return;
    }
    if (existingReport) {
      errorMessage.value = "Raporti për këtë datë është dorëzuar.";
      await load();
      return;
    }

    const projectName = isOtherProject.value
      ? `Tjeter - ${form.otherProjectName.trim()}`
      : form.projectName;
    const payload = {
      employee_id: currentUserId.value,
      report_date: form.reportDate,
      project_name: projectName,
      content: form.todayWork,
      completed_tasks: form.completedTasks,
      problems: form.problems || null,
      hours_worked: form.hoursWorked ? Number(form.hoursWorked) : null,
      project_status: form.projectStatus,
      tomorrow_plan: form.tomorrowPlan,
    };
    let error: { message: string; statusCode?: number } | null = null;
    try {
      await $fetch("/api/reports/request", { method: "POST", body: payload });
    } catch (e: any) {
      error = {
        message: e.data?.message || "Raporti nuk u ruajt.",
        statusCode: e.statusCode || e.status,
      };
    }
    if (error) {
      errorMessage.value = error.message.includes("daily_reports.project_name")
        ? "Databaza nuk është përditësuar për raportet ditore. Ekzekuto supabase/daily_reports_migration.sql në Supabase SQL Editor."
        : error.message;
      if (error.statusCode === 409) await load();
      return;
    }
    lastSubmittedDate.value = form.reportDate;
    successMessage.value =
      "Raporti u dorëzua. Vendimin mund ta ndjekësh te Raportet e fundit.";
    Object.assign(form, {
      projectName: "",
      otherProjectName: "",
      todayWork: "",
      completedTasks: "",
      problems: "",
      hoursWorked: "",
      projectStatus: "in_progress",
      tomorrowPlan: "",
    });
    await load();
  } finally {
    saving.value = false;
  }
}

onMounted(load);
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Raportet ditore"
      description="Shëno gjatë ditës, ruhet vetë. Dërgoje kur të mbarosh."
      icon="i-lucide-notebook-pen"
    >
      <UButton
        label="Raportet e fundit"
        icon="i-lucide-file-clock"
        variant="soft"
        to="/reports/history"
      />
      <UButton
        v-if="!loading && returnedReports.length"
        :label="`Për përmirësim (${returnedReports.length})`"
        icon="i-lucide-pencil-line"
        color="warning"
        variant="soft"
        to="/reports/corrections"
      />
    </HrPageHeader>

    <UCard v-if="loading">
      <USkeleton class="h-64 w-full" />
    </UCard>

    <UCard v-if="!loading" class="hr-card"
      ><template #header
        ><h3 class="font-semibold text-highlighted">Raporti i ditës</h3>
        <p class="mt-1 text-sm text-muted">
          Përshëndetje {{ profileName }}. Emri dhe email-i yt merren
          automatikisht kur e dorëzon këtë raport.
        </p></template
      >
      <UAlert
        v-if="hasSubmittedReport"
        icon="i-lucide-bell-ring"
        color="info"
        variant="subtle"
        class="mb-5"
        title="Raporti për këtë datë është dorëzuar"
        description="Hap Raportet e fundit për gjendjen dhe vendimin, ose Për përmirësim nëse HR ka kërkuar korrigjim. Nuk mund të dorëzosh raport tjetër për të njëjtën datë."
      />
      <UButton
        v-if="hasSubmittedReport && form.reportDate !== todayDate"
        label="Raporto për sot"
        variant="outline"
        class="mb-5"
        @click="form.reportDate = todayDate"
      />
      <UButton
        v-if="!submissionStatusReady"
        label="Riprovo kontrollin e raportit"
        icon="i-lucide-refresh-cw"
        variant="outline"
        class="mb-5"
        @click="load"
      />
      <form @submit.prevent="submitReport">
        <fieldset
          class="m-0 grid min-w-0 gap-5 border-0 p-0 md:grid-cols-2"
          :disabled="reportFormDisabled"
        >
          <UFormField label="1. Data" required
            ><UInput
              v-model="form.reportDate"
              type="date"
              required
              :disabled="reportFormDisabled"
              class="w-full"
          /></UFormField>
          <UFormField
            label="2. Projekti ku jeni i angazhuar aktualisht"
            required
            ><div class="space-y-3">
              <USelect
                v-model="form.projectName"
                :disabled="reportFormDisabled"
                :items="projectItems"
                placeholder="Zgjedh projektin"
                class="w-full"
              />
              <UInput
                v-if="isOtherProject"
                v-model="form.otherProjectName"
                :disabled="reportFormDisabled"
                placeholder="Shkruaj projektin tjetër"
                class="w-full"
              /></div
          ></UFormField>
          <UFormField
            class="md:col-span-2"
            label="3. Çka punove sot? (Përshkrimi i punës në pika të shkurtra)"
            required
            ><UTextarea
              v-model="form.todayWork"
              :disabled="reportFormDisabled"
              placeholder="Enter your answer"
              :rows="4"
              class="w-full"
          /></UFormField>
          <UFormField
            class="md:col-span-2"
            label="4. Detyrat e përfunduara?"
            required
            ><UTextarea
              v-model="form.completedTasks"
              :disabled="reportFormDisabled"
              placeholder="Enter your answer"
              :rows="3"
              class="w-full"
          /></UFormField>
          <UFormField
            class="md:col-span-2"
            label="5. A ke hasur në ndonjë problem?"
            ><UTextarea
              v-model="form.problems"
              :disabled="reportFormDisabled"
              placeholder="Enter your answer"
              :rows="3"
              class="w-full"
          /></UFormField>
          <UFormField label="6. Sa orë ke punuar në këtë projekt?" required
            ><UInput
              v-model="form.hoursWorked"
              :disabled="reportFormDisabled"
              type="number"
              min="0"
              max="24"
              step="0.5"
              placeholder="p.sh. 8"
              class="w-full"
          /></UFormField>
          <UFormField label="7. Statusi i projektit (aktual)" required
            ><USelect
              v-model="form.projectStatus"
              :disabled="reportFormDisabled"
              :items="statuses"
              class="w-full"
          /></UFormField>
          <UFormField
            class="md:col-span-2"
            label="8. Çfarë planifikon të bësh nesër?"
            required
            ><UTextarea
              v-model="form.tomorrowPlan"
              :disabled="reportFormDisabled"
              placeholder="Enter your answer"
              :rows="3"
              class="w-full"
          /></UFormField>
          <div
            class="flex flex-wrap items-center justify-end gap-3 md:col-span-2"
          >
            <p
              v-if="draftSavedAt && !hasSubmittedReport"
              class="mr-auto flex items-center gap-2 text-sm text-muted"
              aria-live="polite"
            >
              <UIcon name="i-lucide-check" class="size-4 text-success" />
              U ruajt si draft në {{ draftSavedAt }}
              <UButton
                type="button"
                size="xs"
                color="neutral"
                variant="ghost"
                label="Fshi draftin"
                @click="clearDraft"
              />
            </p>
            <UButton
              type="submit"
              label="Dërgo raportin"
              :loading="saving"
              :disabled="reportFormDisabled"
            />
          </div>
        </fieldset>
      </form>
    </UCard>
  </section>
</template>
