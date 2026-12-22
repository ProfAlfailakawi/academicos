/**
 * أدوار «ملخص المؤسسة»: من يقبله الخادم في كل قراءةٍ تطلبها الصفحة
 * (/api/control-plane و/api/analytics/product و/api/institution/command-center).
 * الرابط والقائمة والاقتراح والمسار تقرأ هذه القائمة وحدها، فلا يُعرض بابٌ لا يُفتح.
 */
export const CONTROL_ROLES: ReadonlySet<string> = new Set([
  "department_admin",
  "college_admin",
  "university_admin",
  "ai_governance_officer",
  "national_admin",
  "admin",
  "superadmin",
  "root_owner",
]);

/** التوأم المنهجي: من يقبله الخادم في /api/intelligence/curriculum-twin بالضبط. */
export const CURRICULUM_ROLES: ReadonlySet<string> = new Set([
  "department_admin",
  "college_admin",
  "university_admin",
  "accreditation_officer",
  "admin",
  "superadmin",
  "root_owner",
]);
