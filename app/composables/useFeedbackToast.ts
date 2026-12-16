import type { Ref } from "vue";

type Message = Ref<string | null | undefined>;

/**
 * Shows page feedback as Nuxt UI toasts. Pages keep setting their existing
 * success/error refs; every change to a non-empty value raises one toast.
 * The refs are not cleared, so logic that reads them (retry buttons,
 * conditional states) keeps working.
 */
export function useFeedbackToast(
  success?: Message | null,
  error?: Message | null,
  options: { errorTitle?: string } = {},
) {
  const toast = useToast();
  // flush "sync": a ref cleared and set again in the same tick still toasts.
  if (success)
    watch(
      success,
      (value) => {
        if (value)
          toast.add({
            title: value,
            color: "success",
            icon: "i-lucide-circle-check",
          });
      },
      { flush: "sync" },
    );
  if (error)
    watch(
      error,
      (value) => {
        if (value)
          toast.add({
            title: options.errorTitle || "Gabim",
            description: value,
            color: "error",
            icon: "i-lucide-circle-alert",
          });
      },
      { flush: "sync" },
    );
  return toast;
}
