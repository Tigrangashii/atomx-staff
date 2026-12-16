/** Files that can be attached to a task. The server decides the type from the name. */
export const MAX_ATTACHMENT_BYTES = 4 * 1024 * 1024;

const TYPES: Record<string, string> = {
  pdf: "application/pdf",
  png: "image/png",
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  webp: "image/webp",
  txt: "text/plain",
  csv: "text/csv",
  docx: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
  xlsx: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
  pptx: "application/vnd.openxmlformats-officedocument.presentationml.presentation",
  zip: "application/zip",
};

export const ATTACHMENT_ACCEPT = Object.keys(TYPES)
  .map((e) => `.${e}`)
  .join(",");

/** null when the extension is not allowed. */
export function attachmentType(fileName: string): string | null {
  const extension = fileName.split(".").pop()?.toLowerCase() || "";
  return fileName.includes(".") ? (TYPES[extension] ?? null) : null;
}

/** Folders and control characters are removed; the name is only a label. */
export function cleanFileName(fileName: string): string {
  const base = fileName.split(/[\\/]/).pop() || "";
  const clean = base.replace(/[\u0000-\u001f\u007f]/g, "").trim();
  if (clean.length <= 200) return clean;
  const extension = clean.split(".").pop() || "";
  return `${clean.slice(0, 190)}.${extension.slice(0, 8)}`;
}

export function formatBytes(bytes: number): string {
  return bytes < 1024 * 1024
    ? `${Math.max(1, Math.round(bytes / 1024))} KB`
    : `${(bytes / 1024 / 1024).toFixed(1)} MB`;
}
