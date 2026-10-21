import {
  buildHrPrintHtml,
  type HrPrintSection,
} from "~~/shared/utils/hr-print";
export function useHrPrint() {
  const { config } = useHrWorkflow();
  const toast = useToast();
  const canPrint = computed(
    () =>
      Boolean(config.value.actorId) &&
      ["manager", "owner"].includes(config.value.role),
  );
  async function print(title: string, sections: HrPrintSection[]) {
    if (!canPrint.value || !sections.length) return;
    const frame = document.createElement("iframe");
    frame.setAttribute("title", "Printimi i dokumentit");
    frame.style.cssText =
      "position:fixed;width:210mm;height:297mm;left:-10000px;top:0;border:0";
    document.body.appendChild(frame);
    const cleanup = () => frame.remove();
    const timeout = setTimeout(cleanup, 300_000);
    try {
      const doc = frame.contentDocument!;
      doc.open();
      doc.write(
        buildHrPrintHtml(
          title,
          sections,
          new URL("/images/atomx-logo.png", window.location.origin).href,
        ),
      );
      doc.close();
      let imageTimeout: ReturnType<typeof setTimeout> | undefined;
      try {
        await Promise.race([
          Promise.all([...doc.images].map((img) => img.decode())),
          new Promise((_, reject) => {
            imageTimeout = setTimeout(
              () => reject(new Error("Logo timeout")),
              10_000,
            );
          }),
        ]);
      } finally {
        clearTimeout(imageTimeout);
      }
      await doc.fonts.ready;
      frame.contentWindow!.onafterprint = () => {
        clearTimeout(timeout);
        cleanup();
      };
      frame.contentWindow!.focus();
      frame.contentWindow!.print();
    } catch {
      clearTimeout(timeout);
      cleanup();
      toast.add({
        title: "Printimi nuk u përgatit",
        description: "Logoja ose dokumenti nuk u ngarkua. Provo përsëri.",
        color: "error",
      });
    }
  }
  return { print, canPrint };
}
