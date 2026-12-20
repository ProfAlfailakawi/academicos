import React, { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router';
import { ChevronLeft, ChevronRight, Clock3 } from 'lucide-react';
import { api } from '../lib/api';
import type { ProjectDNA } from '../types';
import { PageHeader } from '../components/PageHeader';
import { Card, CardContent } from '../components/ui/card';
import { EmptyState } from '../components/EmptyState';
import { Skeleton } from '../components/ui/Skeleton';
import { formatDate, formatDateTime, useI18n } from '../lib/i18n';

export function Calendar() {
  const { t, locale } = useI18n();
  const [projects, setProjects] = useState<ProjectDNA[] | null>(null);
  useEffect(() => { api.projects().then(r => setProjects(r.projects)).catch(() => setProjects([])); }, []);
  const events = useMemo(() => (projects || []).flatMap(p => [
    ...(p.deadlines?.final ? [{ id:`f_${p.id}`, title:p.title, subtitle:t('calendar.finalSubmission'), date:p.deadlines.final, projectId:p.id }] : []),
    ...(p.deadlines?.milestones ?? []).map(m => ({ id:m.id,title:m.title,subtitle:p.title,date:m.date,projectId:p.id })),
    ...(p.tasks ?? []).filter(t => t.dueDate).map(t => ({ id:t.id,title:t.title,subtitle:p.title,date:t.dueDate!,projectId:p.id })),
  ]).sort((a,b)=>a.date.localeCompare(b.date)), [projects]);
  // Rows are grouped by month; every event is still rendered (inside its month),
  // so each month badge equals the rows under it. The month that holds the next
  // upcoming event starts open; the rest are collapsed. Chosen from the data only.
  const monthGroups = useMemo(() => {
    const m = new Map<string, typeof events>();
    for (const e of events) { const k = e.date.slice(0, 7); m.set(k, [...(m.get(k) || []), e]); }
    return [...m.entries()].map(([key, items]) => ({ key, items }));
  }, [events]);
  const openKey = useMemo(() => {
    const now = new Date().toISOString().slice(0, 7);
    return (monthGroups.find((g) => g.key >= now) || monthGroups[monthGroups.length - 1])?.key;
  }, [monthGroups]);
  type Ev = (typeof events)[number];
  const [monthKey, setMonthKey] = React.useState<string>('');
  const [dayKey, setDayKey] = React.useState<string>('');
  const activeMonth = monthKey || openKey || new Date().toISOString().slice(0, 7);
  const byDay = useMemo(() => { const m = new Map<string, Ev[]>(); for (const e of events) { const k = e.date.slice(0, 10); m.set(k, [...(m.get(k) || []), e]); } return m; }, [events]);
  // الأوقات الصحيحة فقط: إن اتفقت كل المواعيد على الدقيقة نفسها فهي طابع إنشاء لا وقتٌ حقيقي، فلا تُعرض.
  const showTimes = useMemo(() => new Set(events.map((e) => (e.date.length > 10 ? new Date(e.date).toTimeString().slice(0, 5) : ''))).size > 1, [events]);
  const [yy, mm] = activeMonth.split('-').map(Number);
  const daysInMonth = new Date(Date.UTC(yy, mm, 0)).getUTCDate();
  const lead = new Date(Date.UTC(yy, mm - 1, 1)).getUTCDay(); // الأحد أول الأسبوع
  const shift = (d: number) => { const dt = new Date(Date.UTC(yy, mm - 1 + d, 1)); setMonthKey(dt.toISOString().slice(0, 7)); setDayKey(''); };
  const todayKey = new Date().toISOString().slice(0, 10);
  const weekdays = Array.from({ length: 7 }, (_, i) => formatDate(new Date(Date.UTC(2023, 0, 1 + i, 12)).toISOString(), locale, { weekday: 'short' } as Intl.DateTimeFormatOptions));
  const monthLabel = formatDate(`${activeMonth}-01T12:00:00Z`, locale, { month: 'long', year: 'numeric', calendar: 'gregory' } as Intl.DateTimeFormatOptions);
  const listed = (dayKey ? byDay.get(dayKey) || [] : events.filter((e) => e.date.startsWith(activeMonth)));
  return <div className="space-y-7"><PageHeader eyebrow={t("ui.semesterOs")} title={t('calendar.title')} description={t('calendar.description')}/>{projects===null?<Skeleton shape="panel"/>:events.length?<>
    <Card><CardContent className="p-3 md:p-5 space-y-3">
      <div className="flex items-center justify-between gap-2">
        <button type="button" onClick={() => shift(-1)} className="focus-ring grid h-11 w-11 place-items-center rounded-xl hover:bg-[var(--panel-2)]" aria-label={t('calendar.prevMonth')}><ChevronLeft size={18} className="rtl:hidden"/><ChevronRight size={18} className="hidden rtl:block"/></button>
        <h2 className="section-title">{monthLabel}</h2>
        <button type="button" onClick={() => shift(1)} className="focus-ring grid h-11 w-11 place-items-center rounded-xl hover:bg-[var(--panel-2)]" aria-label={t('calendar.nextMonth')}><ChevronRight size={18} className="rtl:hidden"/><ChevronLeft size={18} className="hidden rtl:block"/></button>
      </div>
      <div className="grid grid-cols-7 gap-1 text-center text-meta muted" aria-hidden="true">{weekdays.map((w, i) => <span key={i}>{w}</span>)}</div>
      <div className="grid grid-cols-7 gap-1">
        {Array.from({ length: lead }, (_, i) => <span key={`b${i}`} aria-hidden="true" />)}
        {Array.from({ length: daysInMonth }, (_, i) => {
          const k = `${activeMonth}-${String(i + 1).padStart(2, '0')}`;
          const n = byDay.get(k)?.length || 0;
          const sel = dayKey === k;
          return <button key={k} type="button" onClick={() => setDayKey(sel ? '' : k)} aria-pressed={sel} aria-label={`${i + 1}${n ? ` — ${n}` : ''}`} disabled={!n} className={`focus-ring relative flex h-12 sm:h-14 flex-col items-center justify-center rounded-xl text-sm mono-number ${sel ? 'brand-bg text-white' : n ? 'brand-soft-bg font-semibold' : 'muted'} ${k === todayKey && !sel ? 'ring-1 ring-[var(--brand)]' : ''} disabled:cursor-default`}>
            {i + 1}{n > 0 && <span className="text-[10px] leading-3 opacity-80">{n}</span>}
          </button>;
        })}
      </div>
    </CardContent></Card>
    <Card><CardContent className="p-2 md:p-3">
      {listed.length ? listed.map((e) => <Link to={`/app/project/${e.projectId}`} key={`${e.projectId}:${e.id}`} className="focus-ring flex items-center gap-3 sm:gap-4 rounded-xl p-2.5 sm:p-3 hover:bg-[var(--panel-2)]"><div className="h-12 min-w-12 px-1.5 rounded-xl brand-soft-bg flex flex-col items-center justify-center shrink-0"><span className="text-meta leading-4 whitespace-nowrap">{formatDate(e.date,locale,{month:'short'})}</span><span className="font-semibold mono-number">{formatDate(e.date,locale,{day:'numeric'})}</span></div><div className="min-w-0 flex-1"><div className="text-sm font-semibold truncate">{e.title}</div><div className="text-meta muted mt-1 truncate">{e.subtitle}</div></div>{showTimes && e.date.length > 10 && <div className="hidden sm:flex items-center gap-1 text-meta muted"><Clock3 size={13}/>{formatDateTime(e.date,locale,{hour:'2-digit',minute:'2-digit'})}</div>}</Link>) : <p className="body-copy p-4">{t('calendar.emptyDescription')}</p>}
    </CardContent></Card>
  </>:<EmptyState title={t('calendar.emptyTitle')} description={t('calendar.emptyDescription')}/>}</div>;
}
