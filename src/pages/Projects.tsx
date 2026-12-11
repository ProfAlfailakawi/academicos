import React, { useEffect, useMemo, useState } from "react";
import { Link } from "react-router";
import { ArrowRight, ChevronDown, Filter, FolderKanban, Plus } from "lucide-react";
import { api } from "../lib/api";
import type { ProjectDNA } from "../types";
import { PageHeader } from "../components/PageHeader";
import { Button } from "../components/ui/button";
import { Card, CardContent } from "../components/ui/card";
import { StatusPill } from "../components/StatusPill";
import { EmptyState } from "../components/EmptyState";
import { DnaDraw, DnaRing } from "../components/dna/DnaKit";
import { useI18n } from "../lib/i18n";
import { Skeleton } from "../components/ui/Skeleton";

export function Projects() {
  const { t } = useI18n();
  const [projects, setProjects] = useState<ProjectDNA[] | null>(null);
  const [filter, setFilter] = useState<"all" | "active" | "completed">("all");
  useEffect(() => {
    api
      .projects()
      .then((r) => setProjects(r.projects))
      .catch(() => setProjects([]));
  }, []);
  const visible = useMemo(
    () =>
      (projects || []).filter(
        (p) =>
          filter === "all" ||
          (filter === "completed"
            ? p.status === "completed"
            : p.status !== "completed"),
      ),
    [projects, filter],
  );
  return (
    <div className="space-y-7">
      <PageHeader
        eyebrow={t("projects.eyebrow")}
        title={t("projects.title")}
        description={t("projects.description")}
        action={
          <Button asChild>
            <Link to="/app/upload">
              <Plus size={17} />
              {t("projects.newAssignment")}
            </Link>
          </Button>
        }
      />
      <div className="flex items-center gap-2.5">
        <Filter size={15} className="muted shrink-0" />
        <div className="segmented responsive-scroll">
          {(
            [
              ["all", t("projects.filterAll")],
              ["active", t("projects.filterActive")],
              ["completed", t("projects.filterCompleted")],
            ] as const
          ).map(([k, l]) => (
            <button
              key={k}
              type="button"
              aria-pressed={filter === k}
              onClick={() => setFilter(k as "all" | "active" | "completed")}
              className="focus-ring"
            >
              {l}
            </button>
          ))}
        </div>
      </div>
      {projects === null ? (
        <Skeleton shape="panel" />
      ) : visible.length ? (
        /* one shared observer: every card's ring draws together, once per session */
        <DnaDraw playKey="projects-list" threshold={0.1} className="grid md:grid-cols-2 xl:grid-cols-3 gap-4">
          {visible.map((p) => (
            <ProjectCard key={p.id} p={p} />
          ))}
        </DnaDraw>
      ) : (
        <EmptyState scene="projects"
          icon={FolderKanban}
          title={t("projects.emptyTitle")}
          description={t("projects.emptyDescription")}
          action={
            <Button asChild>
              <Link to="/app/upload">
                <Plus size={17} />
                {t("projects.newAssignment")}
              </Link>
            </Button>
          }
        />
      )}
    </div>
  );
}
function ProjectCard({ p }: { p: ProjectDNA }) {
  const { t } = useI18n();
  const [open, setOpen] = useState(false);
  const to = `/app/project/${p.id}`;
  const next = p.nextAction || t("projects.reviewWorkspace");
  const detailsId = `project-details-${p.id}`;
  return (
    <>
      {/* Phone: summary first — progress, course, title, state; the rest on tap. */}
      <Card className="sm:hidden">
        <CardContent className="!p-3">
          <Link to={to} className="focus-ring flex items-center gap-3 rounded-xl">
            <DnaRing value={p.progress} size={44} stroke={4} ariaLabel={`${p.progress}%`} />
            <span className="min-w-0 flex-1">
              <span className="block truncate text-xs muted">{p.course}</span>
              <h2 className="mt-1 line-clamp-2 text-sm font-semibold leading-6">{p.title}</h2>
            </span>
            <ArrowRight size={15} className="muted directional-icon shrink-0" />
          </Link>
          <div className="mt-1 flex items-center justify-between gap-3">
            <button
              type="button"
              aria-expanded={open}
              aria-controls={detailsId}
              onClick={() => setOpen((value) => !value)}
              className="focus-ring -ms-1 inline-flex min-h-11 items-center gap-1 rounded-lg px-1 text-xs font-semibold muted"
            >
              {t("support.details")}
              <ChevronDown size={14} aria-hidden="true" className={open ? "rotate-180" : undefined} />
            </button>
            <StatusPill status={p.status} />
          </div>
          <p id={detailsId} hidden={!open} className="body-copy border-t hairline pt-2">
            {next}
          </p>
        </CardContent>
      </Card>
      <Link to={to} className="focus-ring hidden sm:block">
        <Card className="h-full hover:shadow-[var(--shadow)] transition-shadow">
          <CardContent className="h-full flex flex-col">
            <div className="flex justify-between gap-3">
              <div className="h-10 w-10 rounded-xl tone-tile">
                <FolderKanban size={17} />
              </div>
              <StatusPill status={p.status} />
            </div>
            <div className="mt-5 text-xs muted">{p.course}</div>
            <h2 className="section-title mt-1.5 line-clamp-2">{p.title}</h2>
            <p className="body-copy mt-2 line-clamp-2">{next}</p>
            <div className="mt-auto pt-6">
              <div className="flex items-center justify-between gap-3">
                <DnaRing value={p.progress} size={40} stroke={4} ariaLabel={`${p.progress}%`} />
                <ArrowRight size={15} className="muted directional-icon" />
              </div>
            </div>
          </CardContent>
        </Card>
      </Link>
    </>
  );
}
