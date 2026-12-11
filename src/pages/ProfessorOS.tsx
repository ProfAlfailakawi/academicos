import React, { useEffect, useMemo, useState } from "react";
import { Link } from "react-router";
import { Activity, BookOpen, BrainCircuit, Check, ChevronRight, ClipboardPlus, Copy, GraduationCap, Link2, Plus, Send, ShieldCheck, Sparkles, Target } from "lucide-react";
import { api } from "../lib/api";
import type { AIUsagePolicy, CourseRecord, FacultyAutomationBrief } from "../types";
import { Button } from "../components/ui/button";
import { Card, CardContent } from "../components/ui/card";
import { useI18n } from "../lib/i18n";
import { localizedUiError } from "../lib/ui-error";
import { SegmentRing, SeverityDot, type Tone } from "../components/Infographics";
import { DnaCountUp } from "../components/dna/DnaKit";
import { useRiseOnce } from "../components/dna/useDrawIn";
import { InlineLoader, AcademicLoader } from "../components/ui/AcademicLoader";
import { CoursePane } from "../components/course/CoursePane";
import { useAuth } from "../contexts/AuthContext";

type PolicyPreset={level:1|2|4;title:string;summary:string;allowed:string[];prohibited:string[];disclosureRequired:boolean};
const SELECTED_KEY='academicos.courses.selected';
/* الشاشة الداخلية للـDuo بالعرض: مقاس «وضع الكتاب» نفسه في duo-edges.css. */
const SPREAD='(min-width: 721px) and (max-width: 1000px) and (min-height: 520px) and (max-height: 960px) and (orientation: landscape)';
function useSpread(){const[on,setOn]=useState(()=>window.matchMedia(SPREAD).matches);useEffect(()=>{const q=window.matchMedia(SPREAD);const f=()=>setOn(q.matches);f();q.addEventListener('change',f);return()=>q.removeEventListener('change',f)},[]);return on}
function storedCourse(){try{return window.sessionStorage.getItem(SELECTED_KEY)||''}catch{return ''}}

/** «الرئيسية» = النظرة العامة؛ «المقررات» (/app/professor) = المقررات وتكليفاتها أولاً. */
export function ProfessorOS({view='overview'}:{view?:'overview'|'courses'}){
  useRiseOnce(); // hero/pulse entrance rise plays once per session
  const{t}=useI18n();
  const{user}=useAuth();
  const coursesView=view==='courses';
  /* غير الأستاذ والمنسّق رئيسيته صفحة أخرى: تبقى النظرة العامة تحت المقررات كي لا يفقدها. */
  const keepOverview=!coursesView||!['professor','course_coordinator'].includes(user?.role||'');
  const duo=document.documentElement.dataset.device==='duo';
  const spread=useSpread();
  const desk=coursesView&&duo;
  const[selectedId,setSelectedId]=useState(storedCourse);
  const choose=(id:string)=>{setSelectedId(id);try{window.sessionStorage.setItem(SELECTED_KEY,id)}catch{/* تخزين محجوب */}};
  const presets=useMemo<PolicyPreset[]>(()=>[
    {level:1,title:t('prof2.policy1'),summary:t('prof2.policy1Desc'),allowed:[t('prof2.allowExplain'),t('prof2.allowBrainstorm'),t('prof2.allowPlan')],prohibited:[t('prof2.blockSubmit'),t('prof2.blockFakeSources')],disclosureRequired:false},
    {level:2,title:t('prof2.policy2'),summary:t('prof2.policy2Desc'),allowed:[t('prof2.allowReview'),t('prof2.allowGaps'),t('prof2.allowLanguage')],prohibited:[t('prof2.blockFullSubmission'),t('prof2.blockFakeData')],disclosureRequired:true},
    {level:4,title:t('prof2.policy4'),summary:t('prof2.policy4Desc'),allowed:[t('prof2.allowPlan'),t('prof2.allowDraft'),t('prof2.allowReview'),t('prof2.allowViva')],prohibited:[t('prof2.blockFakeSources'),t('prof2.blockFakeClaims'),t('prof2.blockHideAI')],disclosureRequired:true},
  ],[t]);
  const copilotPrompts=useMemo(()=>[t('prof2.promptGap'),t('prof2.promptQuestions'),t('prof2.promptPublish')],[t]);
  const[courses,setCourses]=useState<CourseRecord[]>([]);const[brief,setBrief]=useState<FacultyAutomationBrief|null>(null);const[loading,setLoading]=useState(true);const[creating,setCreating]=useState(false);const[linkBusy,setLinkBusy]=useState('');const[latestLink,setLatestLink]=useState('');const[showCreate,setShowCreate]=useState(false);const[notice,setNotice]=useState('');const[copilotQuery,setCopilotQuery]=useState('');const[copilotBusy,setCopilotBusy]=useState(false);const[copilot,setCopilot]=useState<Awaited<ReturnType<typeof api.facultyCopilot>>|null>(null);const[form,setForm]=useState({code:'',title:'',term:'',policyLevel:2 as 1|2|4});
  function refresh(){
    setLoading(true);
    setNotice('');
    Promise.allSettled([api.courses(),api.facultyAutomation()])
      .then(([c,b])=>{
        if(c.status==='fulfilled'){
          setCourses(c.value.courses);
        }else{
          console.error('ProfessorOS courses load failed',c.reason);
          setNotice(localizedUiError(c.reason,t,'prof2.courseError'));
        }

        if(b.status==='fulfilled'){
          setBrief(b.value.brief);
        }else{
          console.error('ProfessorOS faculty automation load failed',b.reason);
          if(c.status==='fulfilled'){
            setNotice(localizedUiError(b.reason,t,'prof2.copilotError'));
          }
        }
      })
      .catch((error:any)=>{
        console.error('ProfessorOS refresh failed',error);
        setNotice(localizedUiError(error, t, 'prof2.courseError'));
      })
      .finally(()=>setLoading(false));
  }
  useEffect(refresh,[]);
  const preset=useMemo(()=>presets.find(x=>x.level===form.policyLevel)||presets[1],[form.policyLevel,presets]);
  async function createStudentLink(courseId:string){
    setLinkBusy(courseId);
    setNotice('');
    try{
      const result=await api.createJoinCode(courseId,200,120);
      const url=`${window.location.origin}/app/settings#join=${encodeURIComponent(result.secret)}`;
      setLatestLink(url);

      if(navigator.clipboard?.writeText){
        try{
          await navigator.clipboard.writeText(url);
          setNotice(t('prof2.linkReady'));
        }catch(error){
          console.error('ProfessorOS clipboard copy failed',error);
          setNotice(t('prof2.courseReadyNoLink'));
        }
      }else{
        setNotice(t('prof2.courseReadyNoLink'));
      }

      return url;
    }catch(error:any){
      setNotice(localizedUiError(error, t, 'prof2.linkError'));
      return '';
    }finally{
      setLinkBusy('');
    }
  }
  async function createCourse(event:React.FormEvent){event.preventDefault();if(!form.code.trim()||!form.title.trim())return;setCreating(true);setNotice('');try{const aiPolicy:AIUsagePolicy={level:preset.level,summary:preset.summary,allowed:preset.allowed,prohibited:preset.prohibited,disclosureRequired:preset.disclosureRequired,needsConfirmation:false,provenance:'course_policy'};const result=await api.createCourse({code:form.code.trim(),title:form.title.trim(),term:form.term.trim()||undefined,outcomes:[],aiPolicy,status:'active'});setCourses(current=>[result.course,...current]);const studentLink=await createStudentLink(result.course.id);setForm({code:'',title:'',term:'',policyLevel:2});setShowCreate(false);setNotice(studentLink?t('prof2.courseReady'):t('prof2.courseReadyNoLink'));api.facultyAutomation().then(r=>setBrief(r.brief)).catch((error:any)=>{console.error('ProfessorOS faculty automation refresh failed',error);setNotice(localizedUiError(error, t, 'prof2.copilotError'))})}catch(error:any){setNotice(localizedUiError(error, t, 'prof2.courseError'))}finally{setCreating(false)}}
  async function askCopilot(query=copilotQuery){const clean=query.trim();if(!clean)return;setCopilotQuery(clean);setCopilotBusy(true);setCopilot(null);setNotice('');try{setCopilot(await api.facultyCopilot(clean))}catch(error:any){setNotice(localizedUiError(error, t, 'prof2.copilotError'))}finally{setCopilotBusy(false)}}
  const selected=courses.find(c=>c.id===selectedId)||(desk&&spread?courses[0]:undefined);
  const notices=<>{notice&&<div role="status" className="rounded-xl brand-soft-bg p-3 text-xs">{notice}</div>}
    {latestLink&&<div className="rounded-2xl border hairline p-3 flex flex-col sm:flex-row gap-2"><input className="field flex-1" dir="ltr" readOnly value={latestLink} aria-label={t('prof2.studentJoinLink')}/><Button variant="outline" onClick={async()=>{setNotice('');try{if(!navigator.clipboard?.writeText)throw new Error(t('prof2.linkError'));await navigator.clipboard.writeText(latestLink);setNotice(t('prof2.linkCopied'))}catch(error:any){setNotice(localizedUiError(error, t, 'prof2.linkError'))}}}><Copy size={15}/>{t('prof2.copyLink')}</Button></div>}
    {showCreate&&<Card><CardContent><form onSubmit={createCourse} className="space-y-5"><div><div className="eyebrow">{t('prof2.quickSetup')}</div><h2 className="section-title mt-1">{t('prof2.newCourse')}</h2></div><div className="grid md:grid-cols-3 gap-3"><label><span className="text-xs font-semibold">{t('prof2.courseCode')}</span><input className="field mt-2" required maxLength={50} value={form.code} onChange={e=>setForm(c=>({...c,code:e.target.value}))} placeholder="BUS 342"/></label><label className="md:col-span-2"><span className="text-xs font-semibold">{t('prof2.courseName')}</span><input className="field mt-2" required maxLength={220} value={form.title} onChange={e=>setForm(c=>({...c,title:e.target.value}))} placeholder={t('prof2.courseExample')}/></label><label><span className="text-xs font-semibold">{t('prof2.term')}</span><input className="field mt-2" maxLength={100} value={form.term} onChange={e=>setForm(c=>({...c,term:e.target.value}))} placeholder={t('prof2.termExample')}/></label></div><fieldset><legend className="text-xs font-semibold">{t('prof2.allowedQuestion')}</legend><div className="grid md:grid-cols-3 gap-3 mt-3">{presets.map(item=><button key={item.level} type="button" onClick={()=>setForm(c=>({...c,policyLevel:item.level}))} className={`focus-ring text-start rounded-2xl border p-4 ${form.policyLevel===item.level?'brand-soft-bg border-[var(--brand)]':'hairline'}`}><span className="h-9 w-9 rounded-xl bg-[var(--panel)] grid place-items-center"><ShieldCheck size={16}/></span><strong className="block text-sm mt-3">L{item.level} · {item.title}</strong><span className="block text-meta leading-5 muted mt-2">{item.summary}</span></button>)}</div></fieldset><div className="rounded-2xl soft-bg p-4"><div className="flex items-center gap-2"><Sparkles size={15} className="brand-text"/><strong className="text-xs">{t('prof2.studentPolicy')}</strong></div><p className="text-xs leading-6 mt-2">{preset.summary}</p><div className="flex flex-wrap gap-2 mt-3">{preset.allowed.map(item=><span key={item} className="rounded-full bg-[var(--panel)] px-3 py-1 text-meta inline-flex items-center gap-1"><Check size={11}/>{item}</span>)}</div></div><div className="flex justify-end"><Button type="submit" disabled={creating||!form.code.trim()||!form.title.trim()}>{creating?<InlineLoader size={15}/>:<Plus size={15}/>} {t('prof2.createSave')}</Button></div></form></CardContent></Card>}</>;
  const overview=<><section className="grid xl:grid-cols-[.9fr_1.1fr] xl:items-start gap-5"><Card className="overflow-hidden"><CardContent><div className="flex items-center gap-3"><span className="h-11 w-11 rounded-2xl tone-tile"><Activity size={18}/></span><div><div className="eyebrow">{t("ui.classPulse")}</div><h2 className="section-title mt-1">{t('prof2.attention')}</h2></div></div>{loading?<div className="py-12 grid place-items-center"><AcademicLoader size={40} label={t("app.loading")}/></div>:brief?<><div className="grid grid-cols-2 sm:grid-cols-4 gap-2 mt-5"><Pulse label={t('prof2.courses')} value={brief.courses}/><Pulse label={t('prof2.assignments')} value={brief.assignments}/><Pulse label={t('prof2.published')} value={brief.publishedAssignments}/><Pulse label={t('prof2.policyConfirmed')} value={`${brief.health.policyConfirmed}%`}/></div><AttentionRing actions={brief.actions} t={t}/><div className="mt-4 space-y-2">{brief.actions.slice(0,2).map(action=><PulseAction key={action.id} action={action} t={t}/>)}{brief.actions.length>2&&<details className="pulse-more"><summary className="focus-ring cursor-pointer min-h-11 flex items-center justify-center rounded-xl border hairline text-xs font-semibold brand-text">{t("dash.viewAll")} ({brief.actions.length})</summary><div className="mt-2 space-y-2">{brief.actions.slice(2).map(action=><PulseAction key={action.id} action={action} t={t}/>)}</div></details>}{!brief.actions.length&&<div className="rounded-xl brand-soft-bg p-4 text-xs font-semibold">{t('prof2.noGaps')}</div>}</div></>:<p className="body-copy mt-4">{t('prof2.pulseEmpty')}</p>}</CardContent></Card>
      <Card className="overflow-hidden xl:self-start"><CardContent><div className="flex items-center gap-3"><span className="h-11 w-11 rounded-2xl tone-tile"><BrainCircuit size={19}/></span><div><div className="eyebrow">{t("ui.teacherCopilot")}</div><h2 className="section-title mt-1">{t('prof2.askCourses')}</h2></div></div><p className="body-copy mt-3">{t('prof2.copilotDesc')}</p><div className="mt-4 flex gap-2"><textarea value={copilotQuery} onChange={e=>setCopilotQuery(e.target.value)} className="field min-h-24 xl:min-h-36 flex-1" placeholder={t('prof2.copilotPlaceholder')}/><Button className="self-end" onClick={()=>askCopilot()} disabled={copilotBusy||!copilotQuery.trim()}>{copilotBusy?<InlineLoader size={15}/>:<Send size={15}/>} {t('prof2.ask')}</Button></div><div className="flex flex-wrap gap-2 mt-3">{copilotPrompts.map(prompt=><button key={prompt} onClick={()=>askCopilot(prompt)} className="focus-ring rounded-full soft-bg px-3 py-1.5 text-meta font-semibold">{prompt}</button>)}</div>{copilot&&<div className="mt-5 rounded-2xl brand-soft-bg p-4"><div className="flex items-center gap-2 text-xs font-semibold"><Sparkles size={14}/>{t('prof2.recommendation')}</div><p className="text-sm leading-7 mt-2">{copilot.answer}</p>{copilot.suggestions.length>0&&<ul className="mt-3 space-y-1 text-xs leading-6">{copilot.suggestions.slice(0,6).map((item,index)=><li key={index}>• {item}</li>)}</ul>}{copilot.warnings[0]&&<div className="mt-3 text-meta text-warning">{copilot.warnings[0]}</div>}</div>}</CardContent></Card></section>
    <div className="grid md:grid-cols-3 gap-4"><LiteCard icon={ShieldCheck} title={t("ui.aiPolicyBuilder")} text={t('prof2.policyBuilderDesc')}/><LiteCard icon={ClipboardPlus} title={t("ui.assignmentDrop")} text={t('prof2.assignmentDropDesc')}/><LiteCard icon={Target} title={t('prof2.pulseNoSpy')} text={t('prof2.pulseNoSpyDesc')}/></div></>;
  const courseRows=<>{!coursesView&&<div className="flex items-center justify-between gap-3"><div><div className="eyebrow">{t('prof2.yourCourses')}</div><h2 className="section-title mt-1">{t('prof2.onePlace')}</h2></div><span className="text-meta muted shrink-0 whitespace-nowrap">{t("layout.navProfessor")}</span></div>}{loading?<div className="py-14 grid place-items-center"><AcademicLoader size={40} label={t("app.loading")}/></div>:courses.length?<div className={`course-grid grid gap-3 ${coursesView?'':'mt-5'} ${coursesView&&spread&&duo?'grid-cols-1':'md:grid-cols-2'}`}>{courses.map(course=><div key={course.id} className={`rounded-2xl border p-4 ${desk&&selected?.id===course.id?'border-[var(--brand)] brand-soft-bg':'hairline'}`}><div className="flex items-center gap-3"><span className="h-11 w-11 rounded-2xl tone-tile"><BookOpen size={18}/></span>{desk?<button type="button" onClick={()=>choose(!spread&&selected?.id===course.id?'':course.id)} aria-pressed={selected?.id===course.id} className="focus-ring min-w-0 flex-1 min-h-11 text-start rounded-xl"><CourseName course={course} term={course.term||t('prof2.termUnknown')}/></button>:<div className="min-w-0 flex-1"><CourseName course={course} term={course.term||t('prof2.termUnknown')}/></div>}{!(desk&&spread)&&<button onClick={()=>createStudentLink(course.id)} disabled={linkBusy===course.id} className="focus-ring rounded-xl soft-bg h-10 w-10 hidden min-[420px]:grid place-items-center disabled:opacity-50" aria-label={t('prof2.studentJoinLink')}>{linkBusy===course.id?<InlineLoader size={15}/>:<Copy size={15}/>}</button>}<Button asChild size="sm" variant="ghost" className="min-w-11"><Link to={`/app/course/${course.id}`} aria-label={`${course.code} · ${course.title}`}><ChevronRight size={16} className="directional-icon"/></Link></Button></div>{!(desk&&spread)&&<div className="grid grid-cols-1 min-[380px]:grid-cols-2 gap-2 mt-3"><Button asChild variant="outline" size="sm"><Link to={`/app/course/${course.id}?new=assignment`}><ClipboardPlus size={14}/>{t('prof2.newAssignment')}</Link></Button><Button variant="outline" size="sm" onClick={()=>createStudentLink(course.id)}><Link2 size={14}/>{t('prof2.studentLink')}</Button></div>}{desk&&!spread&&selected?.id===course.id&&<div className="mt-3"><CoursePane inline course={course} onStudentLink={()=>createStudentLink(course.id)}/></div>}</div>)}</div>:<div className="rounded-2xl border border-dashed hairline p-10 text-center mt-5"><GraduationCap size={26} className="mx-auto brand-text"/><strong className="block mt-3">{t('prof2.firstCourse')}</strong><p className="text-xs muted mt-2">{t('prof2.firstCourseDesc')}</p><Button className="mt-4" onClick={()=>setShowCreate(true)}><Plus size={15}/>{t('prof2.createCourse')}</Button></div>}</>;
  /* في «المقررات» الصفحة هي القائمة: بلا بطاقةٍ حولها. */
  const courseList=coursesView?<div>{courseRows}</div>:<Card><CardContent>{courseRows}</CardContent></Card>;
  if(coursesView)return <div className="duo-book courses-desk space-y-5 max-w-7xl mx-auto">
    <header className="flex flex-wrap items-end justify-between gap-3"><div className="min-w-0"><div className="eyebrow">{t('prof2.yourCourses')}</div><h1 className="text-2xl md:text-3xl font-black tracking-[-.02em] mt-1">{t('layout.navCourses')}</h1></div><Button onClick={()=>setShowCreate(v=>!v)}><Plus size={16}/>{showCreate?t('prof2.closeForm'):t('prof2.createCourse')}</Button></header>
    {notices}
    {courseList}
    {keepOverview&&overview}
    {desk&&spread&&<aside className="duo-aside">{selected?<CoursePane course={selected} onStudentLink={()=>createStudentLink(selected.id)}/>:loading?<div className="py-14 grid place-items-center"><AcademicLoader size={40} label={t("app.loading")}/></div>:<div className="space-y-3"><LiteCard icon={ShieldCheck} title={t("ui.aiPolicyBuilder")} text={t('prof2.policyBuilderDesc')}/><LiteCard icon={ClipboardPlus} title={t("ui.assignmentDrop")} text={t('prof2.assignmentDropDesc')}/></div>}</aside>}
  </div>
  return <div className="duo-book space-y-7 max-w-7xl mx-auto">
    <section className="teacher-lite-atlas teacher-lite-hero hero-depth panel-flat rounded-[28px] p-6 md:p-9"><div className="grid lg:grid-cols-[1fr_auto] gap-6 items-center"><div><div className="student-proof-chip"><GraduationCap size={14}/>{t("layout.navProfessor")} · {t('prof2.smartLite')}</div><h1 className="text-3xl md:text-[34px] md:leading-[1.3] font-black tracking-[-.03em] mt-5 text-balance">{t('prof2.heroTitle')}</h1><p className="body-copy mt-3 max-w-3xl">{t('prof2.heroDesc')}</p><div className="flex flex-wrap gap-2 mt-6"><Button onClick={()=>setShowCreate(v=>!v)}><Plus size={16}/>{showCreate?t('prof2.closeForm'):t('prof2.createCourse')}</Button>{courses[0]&&<Button asChild variant="outline"><Link to={`/app/course/${courses[0].id}?new=assignment`}><ClipboardPlus size={16}/>{t("ui.assignmentDrop")}</Link></Button>}</div></div><div className="hero-shield h-24 w-24 rounded-[28px] tone-tile"><ShieldCheck size={38}/></div></div></section>
    {notices}
    <div className="duo-aside space-y-7">
    {overview}
    </div>
    {courseList}
  </div>
}
function CourseName({course,term}:{course:CourseRecord;term:string}){return <><strong className="block text-sm line-clamp-2 break-words">{course.code} · {course.title}</strong><span className="text-meta muted block">L{course.aiPolicy.level} · {term}</span></>}
const priorityTone=(p:string):Tone=>p==='critical'?'danger':p==='important'?'warning':'brand';
function PulseAction({action,t}:{action:FacultyAutomationBrief["actions"][number];t:(k:string)=>string}){return <Link to={action.path} className="focus-ring block rounded-xl border hairline p-3 hover:bg-[var(--panel-2)]"><div className="flex justify-between gap-3"><strong className="text-xs">{action.title||t('prof2.actionNeeded')}</strong><span className={`inline-flex items-center gap-1.5 text-meta font-semibold ${action.priority==='critical'?'text-danger':action.priority==='important'?'text-warning':'brand-text'}`}>{t(action.priority==='critical'?'prof2.critical':action.priority==='important'?'prof2.important':'prof2.improve')}<SeverityDot tone={priorityTone(action.priority)}/></span></div><p className="text-meta muted leading-5 mt-1">{action.detail||t('prof2.openCourseAction')}</p></Link>}
function AttentionRing({actions,t}:{actions:Array<{priority:string}>;t:(k:string)=>string}){
  if(!actions.length)return null;
  const groups=(['critical','important','improve'] as const).map(k=>({k,n:actions.filter(a=>(a.priority==='critical'||a.priority==='important'?a.priority:'improve')===k).length,label:t(k==='critical'?'prof2.critical':k==='important'?'prof2.important':'prof2.improve')})).filter(g=>g.n>0);
  return <div className="mt-4 flex items-center gap-4 rounded-xl border hairline p-3"><SegmentRing playKey="prof-attention" size={56} stroke={7} segments={groups.map(g=>({value:g.n,tone:priorityTone(g.k)}))}><span className="text-base font-bold mono-number">{actions.length}</span></SegmentRing><ul className="flex flex-wrap gap-x-4 gap-y-1.5 text-meta font-semibold">{groups.map(g=><li key={g.k} className="inline-flex items-center gap-1.5"><SeverityDot tone={priorityTone(g.k)}/><span>{g.label}</span><span className="mono-number muted">{g.n}</span></li>)}</ul></div>;
}
function Pulse({label,value}:{label:string;value:string|number}){return <div className="brain-stat rounded-xl bg-[var(--bg)] border hairline p-3 text-center"><div className="brain-stat__num text-lg font-bold mono-number">{typeof value==='number'?<DnaCountUp value={value} playKey={`prof-pulse:${label}`}/>:value}</div><div className="text-xs muted mt-1">{label}</div></div>}
function LiteCard({icon:Icon,title,text}:{icon:React.ElementType;title:string;text:string}){return <Card><CardContent><span className="h-11 w-11 rounded-2xl tone-tile"><Icon size={19}/></span><h2 className="text-base font-bold mt-4">{title}</h2><p className="text-xs leading-6 muted mt-2">{text}</p></CardContent></Card>}
