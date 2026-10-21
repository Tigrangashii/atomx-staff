export const staffPhotoMaxBytes = 2 * 1024 * 1024;

export function isStaffPhotoPath(
  path: unknown,
  employeeId: string,
): path is string {
  return (
    typeof path === "string" &&
    path.startsWith(`${employeeId}/`) &&
    /^[0-9a-f-]{36}\/[0-9a-f-]{36}\.(jpg|png|webp)$/.test(path)
  );
}

export function staffPhotoSource(id: string | null | undefined, path: unknown) {
  return id && isStaffPhotoPath(path, id)
    ? `/api/staff/${encodeURIComponent(id)}/photo?v=${encodeURIComponent(path)}`
    : undefined;
}

export function staffPhotoMime(bytes: Uint8Array): string | null {
  if (bytes.length < 12) return null;
  if ([137, 80, 78, 71, 13, 10, 26, 10].every((v, i) => bytes[i] === v))
    return "image/png";
  if (bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255)
    return "image/jpeg";
  const text = (start: number, end: number) =>
    String.fromCharCode(...bytes.slice(start, end));
  if (text(0, 4) === "RIFF" && text(8, 12) === "WEBP") return "image/webp";
  return null;
}
