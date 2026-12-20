import React, { useEffect, useState } from "react";
import { Link } from "react-router";
import { api } from "../lib/api";
import { useAuth } from "../contexts/AuthContext";
import { useI18n } from "../lib/i18n";
import { PageHeader } from "../components/PageHeader";
import { Card, CardContent } from "../components/ui/card";
import { Skeleton } from "../components/ui/Skeleton";

/** شاشة قراءة فقط لأدوار الاعتماد والوطني والمالي وجهة التوظيف: أرقام قليلة بعناوين واضحة. */
export function RoleBrief() {
  const { t, formatNumber } = useI18n();
  const { user } = useAuth();
  const role = user?.role || "";
  const [tiles, setTiles] = useState<Array<{ key: string; value: number }> | null>(null);
  useEffect(() => {
    let live = true;
    api.roleBrief().then((r) => live && setTiles(r.tiles)).catch(() => live && setTiles([]));
    return () => { live = false; };
  }, []);
  const links: Array<[string, string]> = [
    ...(role === "accreditation_officer" || role === "national_admin" ? [["/app/control", "rolehome.mission.control.title"] as [string, string]] : []),
    ...(role === "national_admin" || role === "finance_admin" ? [["/app/platform", "rolehome.mission.platform.title"] as [string, string]] : []),
    ["/app/search", "rolehome.mission.search.title"],
    ["/app/support", "rolehome.mission.help.title"],
  ];
  const note = role === "finance_admin" || role === "employer" ? t(`rb.note.${role}`) : "";
  return (
    <div className="role-brief duo-book space-y-6">
      <PageHeader eyebrow={t(`demo.role.${role}`)} title={t(`rb.title.${role}`)} description={t("rb.desc")} />
      {tiles === null ? <Skeleton shape="panel" /> : (
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          {tiles.map((x) => (
            <Card key={x.key}><CardContent className="space-y-2">
              <div className="text-3xl font-semibold mono-number">{formatNumber ? formatNumber(x.value) : x.value}</div>
              <div className="text-meta muted">{t(`rb.k.${x.key}`)}</div>
            </CardContent></Card>
          ))}
        </div>
      )}
      {note && <p className="body-copy">{note}</p>}
      <div className="flex flex-wrap gap-2">
        {links.map(([to, key]) => <Link key={to} to={to} className="focus-ring inline-flex min-h-11 items-center rounded-xl soft-bg px-4 text-sm font-semibold">{t(key)}</Link>)}
      </div>
    </div>
  );
}
