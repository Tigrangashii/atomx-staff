<script setup lang="ts">
import {
  ATTACHMENT_ACCEPT,
  attachmentType,
  formatBytes,
  MAX_ATTACHMENT_BYTES,
} from "~~/shared/utils/attachments";

export type Attachment = {
  id: string;
  file_name: string;
  size_bytes: number;
  uploaded_by: string | null;
  uploader_name: string;
};
const props = defineProps<{
  base: string;
  files: Attachment[] | null;
  actorId: string;
  canManage: boolean;
}>();
const emit = defineEmits<{ changed: [message: string] }>();

const input = ref<HTMLInputElement | null>(null);
const busy = ref(false);
const errorMessage = ref("");

async function run(action: () => Promise<unknown>, done: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await action();
    if (done) emit("changed", done);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Veprimi me skedarin dështoi.");
  } finally {
    busy.value = false;
  }
}

async function upload(event: Event) {
  const target = event.target as HTMLInputElement;
  const file = target.files?.[0];
  target.value = "";
  if (!file) return;
  // The server checks again; this only saves a pointless upload.
  if (file.size > MAX_ATTACHMENT_BYTES || !attachmentType(file.name)) {
    errorMessage.value =
      "Lejohen deri në 4 MB: PDF, foto, Word, Excel, PowerPoint, TXT, CSV, ZIP.";
    return;
  }
  const body = new FormData();
  body.append("file", file);
  await run(
    () => $fetch(`${props.base}/attachments`, { method: "POST", body }),
    "Skedari u ngarkua.",
  );
}

const download = (file: Attachment) =>
  run(async () => {
    const { url } = await $fetch<{ url: string }>(
      `${props.base}/attachments/${file.id}`,
    );
    window.location.assign(url);
  }, "");

async function remove(file: Attachment) {
  if (!window.confirm(`Të fshihet "${file.file_name}"?`)) return;
  await run(
    () => $fetch(`${props.base}/attachments/${file.id}`, { method: "DELETE" }),
    "Skedari u fshi.",
  );
}
</script>

<template>
  <section class="space-y-2">
    <div class="flex items-center justify-between gap-2">
      <h3 class="font-semibold text-highlighted">Bashkëngjitjet</h3>
      <UButton
        size="xs"
        variant="outline"
        icon="i-lucide-paperclip"
        label="Shto skedar"
        :loading="busy"
        @click="input?.click()"
      />
      <input
        ref="input"
        type="file"
        class="hidden"
        :accept="ATTACHMENT_ACCEPT"
        aria-label="Zgjidh skedarin"
        @change="upload"
      />
    </div>
    <UAlert
      v-if="errorMessage"
      color="error"
      variant="subtle"
      :description="errorMessage"
    />
    <p v-if="files && !files.length" class="text-muted">Pa skedarë.</p>
    <ul v-if="files?.length" class="space-y-1">
      <li v-for="f in files" :key="f.id" class="flex items-center gap-2">
        <UIcon name="i-lucide-file" class="size-4 shrink-0 text-muted" />
        <button
          type="button"
          class="min-w-0 truncate text-left hover:underline"
          :title="`Shkarko ${f.file_name}`"
          @click="download(f)"
        >
          {{ f.file_name }}
        </button>
        <span class="shrink-0 text-xs text-muted"
          >{{ formatBytes(f.size_bytes) }} · {{ f.uploader_name }}</span
        >
        <UButton
          v-if="canManage || f.uploaded_by === actorId"
          class="ml-auto shrink-0"
          size="xs"
          color="neutral"
          variant="ghost"
          icon="i-lucide-trash-2"
          :aria-label="`Fshi ${f.file_name}`"
          :disabled="busy"
          @click="remove(f)"
        />
      </li>
    </ul>
  </section>
</template>
