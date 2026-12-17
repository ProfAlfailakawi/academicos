/**
 * ودجت أندرويد (google/android/GlanceKit): الصفحةُ صاحبةُ الجلسة تعطي الودجت مفتاحها وتسحبه.
 * المفتاحُ يُصنع ويُحفظ في التطبيق ولا يمرّ بالصفحة، وترويساتُ الجلسة لطلب التسجيل وحده.
 */
type GlancePlugin = {
  enroll: (options: { owner: string; proof: Record<string, string>; headers: Record<string, string> }) => Promise<unknown>;
  clear: () => Promise<unknown>;
};

/** الأدوار التي يقبلها الخادم (STUDENT_ROLES و TEACHER_ROLES في src/server/academic-widget.ts). */
const ROLES = new Set(["student", "student_group_leader", "professor", "course_coordinator"]);

export type GlanceUser = { id: string; role: string; impersonation?: unknown } | null;

export function academicGlanceOwner(user: GlanceUser, demo: boolean): string {
  return user && !demo && !user.impersonation && ROLES.has(user.role) ? `${user.id}|${user.role}` : "";
}

function plugin(): GlancePlugin | null {
  try {
    const cap = typeof window === "undefined" ? null : (window as any).Capacitor;
    return cap?.getPlatform?.() === "android" ? (cap.Plugins?.Glance as GlancePlugin) ?? null : null;
  } catch {
    return null;
  }
}

/** لا يرمي أبداً: الودجت إضافةٌ لا تُعطّل الصفحة. */
export async function syncAcademicGlance(owner: string, language: string, headers: () => Promise<Record<string, string>>) {
  const p = plugin();
  if (!p) return;
  try {
    if (!owner) { await p.clear(); return; }
    await p.enroll({
      owner,
      proof: { language: language === "en" ? "en" : "ar", tzOffset: String(-new Date().getTimezoneOffset() * 60) },
      headers: await headers(),
    });
  } catch {
    /* يعاد عند العودة إلى الصفحة */
  }
}
