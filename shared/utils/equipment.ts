export type EquipmentType = "laptop" | "headphones" | "mouse" | "keyboard";

export const equipmentOptions: { label: string; value: EquipmentType }[] = [
  { label: "Laptop", value: "laptop" },
  { label: "Kufje", value: "headphones" },
  { label: "Maus", value: "mouse" },
  { label: "Tastierë", value: "keyboard" },
];

export function isEquipmentSelection(value: unknown): value is EquipmentType[] {
  return (
    Array.isArray(value) &&
    value.length > 0 &&
    value.length <= equipmentOptions.length &&
    new Set(value).size === value.length &&
    value.every((entry) =>
      equipmentOptions.some((option) => option.value === entry),
    )
  );
}

export function isDateOnly(value: unknown): value is string {
  if (
    typeof value !== "string" ||
    !/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(value) ||
    value.startsWith("0000")
  )
    return false;
  const date = new Date(`${value}T00:00:00Z`);
  return (
    Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value
  );
}

export function isEquipmentPeriod(details: Record<string, unknown>): boolean {
  return (
    isDateOnly(details.pickup_date) &&
    isDateOnly(details.return_date) &&
    details.return_date >= details.pickup_date
  );
}

/** Read new multi-device requests and the original single-device records. */
export function equipmentLabel(details: Record<string, unknown>): string {
  const values = Array.isArray(details.equipment_types)
    ? details.equipment_types
    : [details.equipment_type];
  return (
    values
      .map((value) =>
        value === "other"
          ? "Tjetër"
          : equipmentOptions.find((option) => option.value === value)?.label,
      )
      .filter(Boolean)
      .join(", ") || "—"
  );
}
