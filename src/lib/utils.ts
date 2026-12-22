type ClassInput = string | false | null | undefined | Record<string, boolean | undefined> | ClassInput[];
export function cn(...inputs: ClassInput[]): string {
  const out: string[] = [];
  const visit = (value: ClassInput) => {
    if (!value) return;
    if (typeof value === 'string') out.push(value);
    else if (Array.isArray(value)) value.forEach(visit);
    else Object.entries(value).forEach(([key, enabled]) => enabled && out.push(key));
  };
  inputs.forEach(visit);
  return out.join(' ');
}

/** تاريخ اليوم في الكويت (YYYY-MM-DD)؛ توقيت غرينتش يتأخر يوماً بين منتصف الليل والثالثة فجراً. */
export function kuwaitToday(now: Date = new Date()): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Kuwait", year: "numeric", month: "2-digit", day: "2-digit" }).format(now);
}
