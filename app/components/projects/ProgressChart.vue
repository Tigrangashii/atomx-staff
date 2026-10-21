<script setup lang="ts">
const props = defineProps<{
  series: { month: string; label: string; percentage: number | null }[];
  selectedMonth: string;
}>();
const emit = defineEmits<{ select: [month: string] }>();
const scrollEl = ref<HTMLElement | null>(null);
const chartWidth = ref(920);
let resizeObserver: ResizeObserver | undefined;
function alignSelected() {
  const el = scrollEl.value;
  const index = props.series.findIndex(
    (item) => item.month === props.selectedMonth,
  );
  if (!el || index < 0) return;
  el.scrollLeft =
    52 + index * ((chartWidth.value - 100) / 11) - el.clientWidth / 2;
}
onMounted(() => {
  if (!scrollEl.value) return;
  resizeObserver = new ResizeObserver(([entry]) => {
    if (!entry) return;
    chartWidth.value = Math.max(640, entry.contentRect.width);
    void nextTick().then(alignSelected);
  });
  resizeObserver.observe(scrollEl.value);
});
watch(
  () => [props.selectedMonth, props.series],
  () => {
    void nextTick().then(alignSelected);
  },
);
onBeforeUnmount(() => resizeObserver?.disconnect());
const points = computed(() =>
  props.series.map((item, index) => ({
    ...item,
    x: 52 + index * ((chartWidth.value - 100) / 11),
    y: item.percentage === null ? 244 : 244 - item.percentage * 2.2,
  })),
);
// Missing months break the line: no invented zeroes or interpolation.
const segments = computed(() => {
  const groups: (typeof points.value)[] = [];
  let group: typeof points.value = [];
  for (const point of points.value) {
    if (point.percentage === null) {
      if (group.length) groups.push(group);
      group = [];
    } else group.push(point);
  }
  if (group.length) groups.push(group);
  return groups.map((items) => {
    const line = items
      .map((item, index) => `${index ? "L" : "M"}${item.x},${item.y}`)
      .join(" ");
    return {
      line,
      area: `${line} L${items.at(-1)!.x},244 L${items[0]!.x},244 Z`,
    };
  });
});
</script>

<template>
  <figure class="progress-chart" aria-label="Grafiku i progresit mujor">
    <div
      ref="scrollEl"
      class="progress-chart-scroll"
      tabindex="0"
      aria-label="Grafiku sipas muajve; lëviz horizontalisht në ekran të vogël"
    >
      <svg
        :viewBox="`0 0 ${chartWidth} 300`"
        class="progress-chart-svg"
        role="img"
        aria-label="Përqindjet mujore nga 0 deri në 100. Muajt pa raportim shfaqen bosh."
      >
        <g v-for="tick in [0, 25, 50, 75, 100]" :key="tick">
          <line
            x1="52"
            :x2="chartWidth - 48"
            :y1="244 - tick * 2.2"
            :y2="244 - tick * 2.2"
            class="chart-grid"
          />
          <text
            x="38"
            :y="248 - tick * 2.2"
            text-anchor="end"
            class="chart-axis"
          >
            {{ tick }}%
          </text>
        </g>
        <template v-for="point in points" :key="point.month">
          <rect
            v-if="point.month === selectedMonth"
            :x="point.x - 25"
            y="18"
            width="50"
            height="234"
            rx="10"
            class="chart-selection"
          />
        </template>
        <g v-for="(segment, index) in segments" :key="index">
          <path :d="segment.area" class="chart-area" />
          <path :d="segment.line" class="chart-line" />
        </g>
        <g
          v-for="point in points"
          :key="point.month"
          class="chart-point"
          @click="emit('select', point.month)"
        >
          <title>
            {{ point.label }}:
            {{
              point.percentage === null ? "Pa raportim" : `${point.percentage}%`
            }}
          </title>
          <circle
            v-if="point.percentage !== null"
            :cx="point.x"
            :cy="point.y"
            r="5"
            class="chart-dot"
          />
          <text
            v-if="point.percentage !== null"
            :x="point.x"
            :y="point.y - 13"
            text-anchor="middle"
            class="chart-value"
          >
            {{ point.percentage }}%
          </text>
          <text
            :x="point.x"
            y="280"
            text-anchor="middle"
            :class="[
              'chart-axis',
              { 'chart-selected-label': point.month === selectedMonth },
            ]"
          >
            {{ point.label.slice(0, 3) }}
          </text>
        </g>
      </svg>
    </div>
    <figcaption
      class="mt-2 flex flex-wrap items-center gap-4 text-xs text-muted"
    >
      <span class="inline-flex items-center gap-2"
        ><span class="size-2 rounded-full bg-primary" /> Progresi i
        raportuar</span
      >
      <span>Muajt pa raportim nuk llogariten si 0%.</span>
    </figcaption>
    <ul class="sr-only">
      <li v-for="item in series" :key="item.month">
        {{ item.label }}:
        {{ item.percentage === null ? "Pa raportim" : `${item.percentage}%` }}
      </li>
    </ul>
  </figure>
</template>

<style scoped>
.progress-chart {
  margin: 0;
  min-width: 0;
}
.progress-chart-scroll {
  overflow-x: auto;
  scrollbar-width: thin;
  border-radius: 10px;
}
.progress-chart-svg {
  display: block;
  width: 100%;
  min-width: 640px;
  height: 300px;
}
.chart-grid {
  stroke: var(--border);
  stroke-dasharray: 4 5;
}
.chart-axis {
  fill: var(--muted);
  font-size: 11px;
}
.chart-selection {
  fill: var(--primary-soft);
  opacity: 0.7;
}
.chart-line {
  stroke: var(--ui-primary);
  stroke-width: 3;
  stroke-linecap: round;
  stroke-linejoin: round;
  fill: none;
}
.chart-area {
  fill: var(--primary-soft);
  opacity: 0.5;
}
.chart-point {
  cursor: pointer;
}
.chart-dot {
  fill: var(--ui-primary);
  stroke: var(--surface);
  stroke-width: 3;
}
.chart-value {
  fill: var(--ui-primary);
  font-size: 12px;
  font-weight: 650;
}
.chart-selected-label {
  fill: var(--ui-primary);
  font-weight: 650;
}
</style>
