<script setup lang="ts">
import type { HrCase } from "~~/shared/types/hr";
import {
  ownReports,
  reportFields,
  reportProjectStatuses,
} from "~~/shared/utils/personal-reports";
import { formatReportSubmission } from "~~/shared/utils/report-submission";
import { TABLE_PAGE_SIZE } from "~~/shared/utils/pagination";

const props = defineProps<{ mode: "history" | "corrections" }>();
const route = useRoute();
const { config, init, cases } = useHrWorkflow();
const items = ref<HrCase[]>([]);
const loading = ref(true);
const refreshing = ref(false);
const error = ref("");
const success = ref("");
const reports = computed(() => ownReports(items.value, config.value.actorId));
const corrections = computed(() =>
  reports.value.filter((item) => item.state === "returned"),
);
const visible = computed(() =>
  props.mode === "history" ? reports.value.slice(0, 5) : corrections.value,
);
const { page, pageRows } = useHrPagination(visible);
const openReports = ref<string[]>([]);
const historyItems = computed(() =>
  visible.value.map((report) => ({
    value: report.id,
    label: `Raporti Datës ${report.details.report_date} · ${report.details.project_name}`,
    report,
  })),
);
watch(historyItems, (entries) => {
  openReports.value = openReports.value.filter((id) =>
    entries.some((entry) => entry.value === id),
  );
});
let version = 0;
async function load() {
  const current = ++version;
  refreshing.value = true;
  error.value = "";
  try {
    const [, rows] = await Promise.all([init(), cases("report", true)]);
    if (current === version) {
      items.value = rows;
      await nextTick();
      if (current === version) focusCorrection();
    }
  } catch (e: any) {
    if (current === version)
      error.value =
        e.data?.message || "Raportet nuk u ngarkuan. Provo përsëri.";
  } finally {
    if (current === version) {
      loading.value = false;
      refreshing.value = false;
    }
  }
}
async function corrected(id: string) {
  // Remove immediately after the successful save, even if refreshing the list fails.
  items.value = items.value.filter((item) => item.id !== id);
  success.value =
    "Raporti u ridërgua për shqyrtim te HR. Data origjinale dhe historiku janë ruajtur.";
  await load();
}
function fieldValue(item: HrCase, key: string) {
  const value = item.details[key];
  if (key === "project_status")
    return (
      reportProjectStatuses.find((status) => status.value === value)?.label ||
      value ||
      "—"
    );
  return value === null || value === undefined || value === ""
    ? "—"
    : String(value);
}
function focusCorrection() {
  if (props.mode !== "corrections" || typeof route.query.report !== "string")
    return;
  const index = visible.value.findIndex(
    (item) => item.id === route.query.report,
  );
  if (index >= 0) page.value = Math.floor(index / TABLE_PAGE_SIZE) + 1;
}
watch(() => route.query.report, focusCorrection);
onMounted(load);
onBeforeUnmount(() => {
  version++;
});
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      :title="
        mode === 'history' ? 'Raportet e fundit' : 'Raportet për përmirësim'
      "
      :description="
        mode === 'history'
          ? 'Pesë raportet e fundit që ke dorëzuar, me përmbajtjen dhe gjendjen e shqyrtimit.'
          : 'Lexo komentin e HR-së, përmirëso përgjigjet ekzistuese dhe ridërgo të njëjtin raport.'
      "
      :icon="mode === 'history' ? 'i-lucide-history' : 'i-lucide-pencil-line'"
    >
      <UButton
        to="/reports"
        label="Dorëzo raport"
        icon="i-lucide-arrow-left"
        color="neutral"
        variant="outline"
      />
      <UButton
        v-if="mode === 'corrections'"
        to="/reports/history"
        label="Raportet e fundit"
        variant="soft"
        icon="i-lucide-history"
      />
      <UButton
        v-if="mode === 'history' && !loading && corrections.length"
        to="/reports/corrections"
        :label="`Për përmirësim (${corrections.length})`"
        color="warning"
        variant="soft"
        icon="i-lucide-pencil-line"
      />
      <UButton
        label="Rifresko"
        icon="i-lucide-refresh-cw"
        color="neutral"
        variant="ghost"
        :loading="refreshing"
        @click="load"
      />
    </HrPageHeader>
    <UAlert v-if="error" color="error" :description="error" />
    <UAlert v-if="success" color="success" :description="success" />
    <USkeleton v-if="loading" class="h-64 w-full" />
    <template v-else>
      <UCard v-if="!visible.length && !error" class="hr-card">
        <HrEmptyState
          :title="
            mode === 'history'
              ? 'Ende nuk ke dorëzuar raporte'
              : 'Nuk ke raporte për përmirësim'
          "
        />
      </UCard>
      <template v-if="mode === 'corrections'">
        <HrReportCorrection
          v-for="item in pageRows"
          :key="item.id"
          :case-id="item.id"
          @changed="corrected(item.id)"
        />
      </template>
      <UAccordion
        v-else-if="historyItems.length"
        v-model="openReports"
        :items="historyItems"
        type="multiple"
        trailing-icon="i-lucide-chevron-down"
        :ui="{
          root: 'space-y-3',
          item: 'overflow-hidden rounded-xl border border-default bg-default last:border-b',
          trigger: 'gap-3 px-5 py-4 text-left hover:no-underline',
          label: 'min-w-0 flex-1',
          trailingIcon: 'size-5 shrink-0 text-muted',
          body: 'space-y-5 border-t border-default px-5 py-5',
        }"
      >
        <template #default="{ item: entry }">
          <span class="flex flex-wrap items-center justify-between gap-3">
            <span class="min-w-0">
              <span
                role="heading"
                aria-level="3"
                class="block break-words text-base font-semibold text-highlighted"
                >{{ entry.label }}</span
              >
              <span class="mt-1 block text-xs font-normal text-muted"
                >Dorëzuar më
                {{ formatReportSubmission(entry.report.created_at) }}</span
              >
            </span>
            <HrStateBadge :state="entry.report.state" />
          </span>
        </template>
        <template #body="{ item: entry }">
          <p
            v-if="['submitted', 'under_review'].includes(entry.report.state)"
            class="mb-4 text-sm text-muted"
          >
            {{
              entry.report.stage === "director"
                ? "Në pritje të vendimit të Drejtorit."
                : "Në pritje të shqyrtimit nga HR."
            }}
          </p>
          <dl class="grid gap-5 sm:grid-cols-2">
            <div
              v-for="field in reportFields"
              :key="field.key"
              :class="field.long ? 'sm:col-span-2' : ''"
            >
              <dt class="text-xs font-medium text-muted">{{ field.label }}</dt>
              <dd
                class="mt-1 whitespace-pre-wrap break-words text-sm text-highlighted"
              >
                {{ fieldValue(entry.report, field.key) }}
              </dd>
            </div>
          </dl>
          <UButton
            v-if="entry.report.state === 'returned'"
            :to="{
              path: '/reports/corrections',
              query: { report: entry.report.id },
              hash: `#report-${entry.report.id}`,
            }"
            label="Përmirëso këtë raport"
            color="warning"
            variant="soft"
            icon="i-lucide-pencil-line"
          />
        </template>
      </UAccordion>
      <HrTableFooter
        v-if="mode === 'corrections' && visible.length"
        v-model:page="page"
        :total="visible.length"
        :printing="false"
      />
    </template>
  </section>
</template>
