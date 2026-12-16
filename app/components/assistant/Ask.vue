<script setup lang="ts">
import { formatDateTimeSq } from "~~/shared/utils/okr";

defineProps<{ configured: boolean }>();

type Answer = { answer: string; truncated: boolean; asOf: string };
const question = ref("");
const asked = ref("");
/** Earlier questions and answers of this conversation. */
const history = ref<{ question: string; answer: string }[]>([]);
const answer = ref<Answer | null>(null);
const busy = ref(false);
const saving = ref(false);
const saved = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);

const examples = [
  {
    icon: "i-lucide-list-checks",
    text: "Cilat janë tri gjërat që duhet të bëj këtë javë?",
  },
  { icon: "i-lucide-triangle-alert", text: "Pse është projekti në rrezik?" },
  { icon: "i-lucide-wallet", text: "Si qëndrojmë me paratë?" },
  { icon: "i-lucide-receipt", text: "Cilat fatura janë të papaguara?" },
  {
    icon: "i-lucide-shield-alert",
    text: "Cilat janë rreziqet më të rëndësishme tani?",
  },
  { icon: "i-lucide-users", text: "Kush t'i marrë detyrat pa përgjegjës?" },
];
/** An example is a whole question, so it is sent right away. */
function askExample(text: string) {
  question.value = text;
  ask();
}
const started = computed(
  () => busy.value || Boolean(answer.value) || history.value.length > 0,
);

async function ask() {
  if (question.value.trim().length < 3 || busy.value) return;
  busy.value = true;
  errorMessage.value = "";
  // The answer on screen becomes part of the conversation.
  if (answer.value)
    history.value = [
      ...history.value,
      { question: asked.value, answer: answer.value.answer },
    ].slice(-3);
  answer.value = null;
  saved.value = false;
  asked.value = question.value.trim();
  // The question now shows in the conversation, so the box is free at once.
  question.value = "";
  try {
    answer.value = await $fetch<Answer>("/api/assistant/ask", {
      method: "POST",
      body: { question: asked.value, history: history.value },
    });
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "AI nuk u përgjigj.");
    // Give the question back so it does not have to be typed again.
    if (!question.value) question.value = asked.value;
  } finally {
    busy.value = false;
  }
}

function newConversation() {
  history.value = [];
  answer.value = null;
  question.value = "";
}

// The answer changes nothing by itself: it can only enter the register as a
// proposal that the Director then approves or rejects.
async function saveAsProposal() {
  saving.value = true;
  errorMessage.value = "";
  successMessage.value = "";
  try {
    await $fetch("/api/governance/save", {
      method: "POST",
      body: {
        action: "decision",
        title: `Propozim nga AI: ${asked.value}`.slice(0, 200),
        context: answer.value!.answer.slice(0, 4000),
      },
    });
    saved.value = true;
    successMessage.value = "U ruajt si propozim te Rreziqet → Vendimet.";
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Propozimi nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <div
    v-if="!configured"
    class="rounded-2xl border border-dashed border-default p-8 text-center text-sm text-muted"
  >
    AI nuk është lidhur ende. Vendos <code>OPENROUTER_API_KEY</code> te
    variablat e serverit dhe rinise aplikacionin.
  </div>

  <div v-else class="mx-auto flex w-full max-w-3xl flex-col gap-6">
    <!-- Before the first question: what can be asked. -->
    <div v-if="!started" class="space-y-5 py-4 text-center">
      <span
        class="mx-auto grid size-14 place-items-center rounded-2xl bg-primary/10 text-primary"
      >
        <UIcon name="i-lucide-sparkles" class="size-7" />
      </span>
      <h2 class="text-xl font-semibold text-highlighted">
        Çfarë do të dish për kompaninë?
      </h2>
      <div class="grid gap-3 text-left sm:grid-cols-2">
        <button
          v-for="e in examples"
          :key="e.text"
          type="button"
          class="flex items-start gap-3 rounded-2xl border border-default bg-default p-4 text-sm transition-colors hover:border-primary/60 hover:bg-primary/5"
          @click="askExample(e.text)"
        >
          <UIcon :name="e.icon" class="mt-0.5 size-5 shrink-0 text-primary" />
          <span class="text-highlighted">{{ e.text }}</span>
        </button>
      </div>
    </div>

    <div v-else class="space-y-4" aria-live="polite">
      <div class="flex justify-end">
        <UButton
          size="xs"
          color="neutral"
          variant="ghost"
          icon="i-lucide-rotate-ccw"
          label="Bisedë e re"
          :disabled="busy"
          @click="newConversation"
        />
      </div>

      <template v-for="(t, i) in history" :key="i">
        <p
          class="ml-auto w-fit max-w-[85%] rounded-2xl rounded-br-md bg-primary px-4 py-2 text-sm text-inverted"
        >
          {{ t.question }}
        </p>
        <p
          class="max-w-[95%] whitespace-pre-wrap rounded-2xl rounded-bl-md border border-default bg-default px-4 py-3 text-sm leading-6"
        >
          {{ t.answer }}
        </p>
      </template>

      <p
        v-if="asked && (busy || answer)"
        class="ml-auto w-fit max-w-[85%] rounded-2xl rounded-br-md bg-primary px-4 py-2 text-sm text-inverted"
      >
        {{ asked }}
      </p>
      <div
        v-if="busy"
        class="flex w-fit items-center gap-2 rounded-2xl border border-default bg-default px-4 py-3 text-sm text-muted"
      >
        <UIcon name="i-lucide-loader-circle" class="size-4 animate-spin" />
        Po shikoj të dhënat…
      </div>
      <div
        v-else-if="answer"
        class="max-w-[95%] space-y-3 rounded-2xl rounded-bl-md border border-default bg-default px-4 py-3 text-sm"
      >
        <p class="whitespace-pre-wrap leading-6 text-highlighted">
          {{ answer.answer }}
        </p>
        <p v-if="answer.truncated" class="text-warning">
          Përgjigjja u ndërpre sepse ishte tepër e gjatë.
        </p>
        <div
          class="flex flex-wrap items-center justify-between gap-2 border-t border-default pt-3"
        >
          <span class="text-xs text-muted">
            Të dhënat e {{ formatDateTimeSq(answer.asOf) }}
          </span>
          <UButton
            size="xs"
            variant="outline"
            icon="i-lucide-gavel"
            :label="saved ? 'U ruajt' : 'Ruaje si propozim vendimi'"
            :loading="saving"
            :disabled="saved"
            @click="saveAsProposal"
          />
        </div>
      </div>
    </div>

    <form
      class="sticky bottom-3 flex items-end gap-2 rounded-2xl border border-default bg-default p-2 shadow-lg focus-within:border-primary"
      @submit.prevent="ask"
    >
      <UTextarea
        v-model="question"
        :rows="1"
        autoresize
        :maxlength="1000"
        variant="none"
        class="flex-1"
        aria-label="Pyetja për AI-në"
        :placeholder="started ? 'Pyet diçka tjetër…' : 'Shkruaj pyetjen…'"
        @keydown.enter.exact.prevent="ask"
      />
      <UButton
        type="submit"
        class="rounded-xl"
        icon="i-lucide-send"
        aria-label="Pyet"
        :loading="busy"
        :disabled="question.trim().length < 3"
      />
    </form>
  </div>
</template>
