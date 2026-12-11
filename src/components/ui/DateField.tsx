import React from "react";
import { CalendarDays } from "lucide-react";
import { formatDate, formatDateTime, useI18n } from "../../lib/i18n";
import { cn } from "../../lib/utils";

/** Branded date / date-time field. The visible text is the value written out in the
 *  user's language; the native input lies transparent on top, so the system picker,
 *  keyboard entry and screen readers behave as before. */
export function DateField({
  type = "date",
  value,
  onChange,
  label,
  showLabel = false,
  className,
}: {
  type?: "date" | "datetime-local";
  value: string;
  onChange: (value: string) => void;
  label: string;
  showLabel?: boolean;
  className?: string;
}) {
  const { t, locale } = useI18n();
  const text = !value
    ? t(type === "date" ? "ui.pickDate" : "ui.pickDateTime")
    : type === "date"
      ? formatDate(`${value}T12:00:00`, locale, { dateStyle: "full" })
      : formatDateTime(value, locale, { dateStyle: "full", timeStyle: "short" });
  return (
    <span className={cn("date-field", className)}>
      <CalendarDays size={18} className="date-field__icon" aria-hidden="true" />
      <span className="date-field__text">
        {showLabel && <span className="date-field__label">{label}</span>}
        <span className="date-field__value" data-empty={!value || undefined}>{text}</span>
      </span>
      <input
        type={type}
        lang={locale}
        aria-label={label}
        value={value}
        onChange={(event) => onChange(event.target.value)}
        onClick={(event) => {
          // Desktop browsers only open the calendar from the (now invisible) indicator.
          try { event.currentTarget.showPicker?.(); } catch { /* typing still works */ }
        }}
      />
    </span>
  );
}
