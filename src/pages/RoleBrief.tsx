import React, { useEffect, useState } from "react";
import { Link } from "react-router";
import { api } from "../lib/api";
import { useAuth } from "../contexts/AuthContext";
import { formatDate, useI18n } from "../lib/i18n";
import { platformResourceLabel, platformStatusLabel } from "../lib/platform-locale";
import type { PlatformRecord, PlatformResourceKey } from "../types";
import { PageHeader } from "../components/PageHeader";
import { EmptyState } from "../components/EmptyState";
import { Card, CardContent } from "../components/ui/card";
import { Skeleton } from "../components/ui/Skeleton";

/** ما يقرؤه الدور أصلًا من سجلات المنصة (canReadPlatformResource في الخادم)؛ لا صلاحية جديدة هنا. */
const ROLE_RECORDS: Record<string, PlatformResourceKey[]> = {
  finance_admin: ["subscriptions", "transactions", "contracts", "licenses"],
  employer: ["challenges", "marketplaceItems"],
};
/** جهة التوظيف ترى في واجهتها المعروض وحده، لا ما زال مسودةً أو قيد المراجعة. */
const NOT_ON_SHOW = new Set(["draft", "review", "rejected", "suspended"]);

/** شاشة قراءة فقط لأدوار الاعتماد والوطني والمالي وجهة التوظيف: أرقام قليلة بعناوين واضحة. */
export function RoleBrief() {
  const { t, locale, formatNumber } = useI18n();
  const { user } = useAuth();
  const role = user?.role || "";
  const [tiles, setTiles] = useState<Array<{ key: string; value: number }> | null>(null);
  // null داخل السجل = تعذّرت قراءته؛ [] = لا سجلات فعلاً.
  const [records, setRecords] = useState<Record<string, PlatformRecord[] | null> | null>(null);
  const resources = ROLE_RECORDS[role] || [];
  useEffect(() => {
    let live = true;
    api.roleBrief().then((r) => live && setTiles(r.tiles)).catch(() => live && setTiles([]));
    return () => { live = false; };
  }, []);
  useEffect(() => {
    let live = true;
    setRecords(null);
    void Promise.all((ROLE_RECORDS[role] || []).map(async (key) => {
      try {
        const rows = (await api.platformRecords(key)).records;
        return [key, role === "employer" ? rows.filter((r) => !NOT_ON_SHOW.has(r.status)) : rows] as const;
      } catch {
        return [key, null] as const;
      }
    })).then((rows) => live && setRecords(Object.fromEntries(rows)));
    return () => { live = false; };
  }, [role]);
  const links: Array<[string, string]> = [
    ...(role === "accreditation_officer" ? [["/app/curriculum-twin", "rolehome.mission.curriculum.title"] as [string, string]] : []),
    ...(role === "national_admin" ? [["/app/control", "rolehome.mission.control.title"] as [string, string]] : []),
    ...(role === "national_admin" || role === "finance_admin" ? [["/app/platform", "rolehome.mission.platform.title"] as [string, string]] : []),
    ...(role === "employer" ? [["/verify-evidence", "pe.verifyTitle"] as [string, string]] : []),
    ["/app/search", "rolehome.mission.search.title"],
    ["/app/support", "rolehome.mission.help.title"],
  ];
  const note = role === "finance_admin" || role === "employer" ? t(`rb.note.${role}`) : "";
  return (
    <div className="role-brief duo-book space-y-6">
      <PageHeader eyebrow={t(`demo.role.${role}`)} title={t(`rb.title.${role}`)} description={t("rb.desc")} />
      {tiles === null ? <Skeleton shape="panel" /> : tiles.length === 0 ? (
        <EmptyState title={t("rb.loadFailed")} description={t("rb.loadFailedHint")} />
      ) : (
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          {tiles.map((x) => (
            <Card key={x.key}><CardContent className="space-y-2">
              <div className="text-3xl font-semibold mono-number">{formatNumber ? formatNumber(x.value) : x.value}</div>
              <div className="text-meta muted">{t(`rb.k.${x.key}`)}</div>
            </CardContent></Card>
          ))}
        </div>
      )}
      {resources.length > 0 && (
        <section aria-labelledby="role-brief-records" className="space-y-3">
          <h2 id="role-brief-records" className="section-title">{t("rb.records")}</h2>
          {records === null ? <Skeleton shape="panel" /> : (
            <div className="grid gap-3 md:grid-cols-2">
              {resources.map((key) => {
                const rows = records[key];
                return (
                  <Card key={key}><CardContent className="space-y-3">
                    <div className="flex items-center justify-between gap-3">
                      <h3 className="font-semibold">{platformResourceLabel(key, locale)}</h3>
                      {rows ? <span className="text-meta muted mono-number">{formatNumber(rows.length)}{rows.length >= 100 ? "+" : ""}</span> : null}
                    </div>
                    {!rows || rows.length === 0 ? (
                      <p className="body-copy">{t(rows ? "plat.noRecords" : "rb.loadFailed")}</p>
                    ) : (
                      <ul className="space-y-2">
                        {rows.slice(0, 3).map((r) => (
                          <li key={r.id} className="rounded-xl border hairline bg-[var(--bg)] p-3">
                            <div className="text-sm font-semibold">{r.title}</div>
                            <div className="text-meta muted mt-1">{platformStatusLabel(r.status, locale)} · {formatDate(r.updatedAt, locale)}</div>
                          </li>
                        ))}
                      </ul>
                    )}
                  </CardContent></Card>
                );
              })}
            </div>
          )}
        </section>
      )}
      {note && <p className="body-copy">{note}</p>}
      <div className="flex flex-wrap gap-2">
        {links.map(([to, key]) => <Link key={to} to={to} className="focus-ring inline-flex min-h-11 items-center rounded-xl soft-bg px-4 text-sm font-semibold">{t(key)}</Link>)}
      </div>
    </div>
  );
}
