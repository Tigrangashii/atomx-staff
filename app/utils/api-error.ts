/** Safe, user-facing message from a $fetch error (server messages are Albanian). */
export function apiErrorMessage(error: unknown, fallback: string): string {
  const data = (
    error as { data?: { message?: unknown; statusMessage?: unknown } }
  )?.data;
  const message = data?.message ?? data?.statusMessage;
  return typeof message === "string" && message.trim() ? message : fallback;
}
