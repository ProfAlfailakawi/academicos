import type { LocaleCode } from "./i18n";

const L = (ar:string,en:string,tr:string,zh:string,hi:string,es:string,fr:string,ur:string):Record<LocaleCode,string> => ({ar,en,tr,zh,hi,es,fr,ur});

type Localized = Record<LocaleCode,string>;

const RESOURCE_LABELS: Record<string, Localized> = {
  institutions:L("المؤسسات","Institutions","Kurumlar","机构","संस्थान","Instituciones","Établissements","ادارے"),
  campuses:L("الحُرُم الجامعية","Campuses","Kampüsler","校区","परिसर","Campus","Campus","کیمپس"),
  departments:L("الأقسام","Departments","Bölümler","院系","विभाग","Departamentos","Départements","شعبے"),
  programs:L("البرامج الأكاديمية","Academic programs","Akademik programlar","学术项目","शैक्षणिक कार्यक्रम","Programas académicos","Programmes académiques","تعلیمی پروگرام"),
  academicTerms:L("الفصول الأكاديمية","Academic terms","Akademik dönemler","学期","शैक्षणिक सत्र","Períodos académicos","Périodes académiques","تعلیمی ادوار"),
  semesterTemplates:L("قوالب الفصول","Semester templates","Dönem şablonları","学期模板","सेमेस्टर टेम्पलेट","Plantillas de semestre","Modèles de semestre","سمسٹر ٹیمپلیٹس"),
  enrollments:L("التسجيلات","Enrollments","Kayıtlar","选课记录","नामांकन","Matrículas","Inscriptions","اندراج"),
  affiliations:L("الانتماءات","Affiliations","Bağlılıklar","隶属关系","संबद्धताएँ","Afiliaciones","Affiliations","وابستگیاں"),
  institutionDirectory:L("دليل المؤسسة","Institution directory","Kurum dizini","机构目录","संस्थान निर्देशिका","Directorio institucional","Annuaire de l'établissement","ادارے کی ڈائریکٹری"),
  templates:L("القوالب","Templates","Şablonlar","模板","टेम्पलेट","Plantillas","Modèles","ٹیمپلیٹس"),
  templateVersions:L("إصدارات القوالب","Template versions","Şablon sürümleri","模板版本","टेम्पलेट संस्करण","Versiones de plantilla","Versions de modèle","ٹیمپلیٹ ورژنز"),
  regionalAcademicStyles:L("الأساليب الأكاديمية الإقليمية","Regional academic styles","Bölgesel akademik stiller","地区学术规范","क्षेत्रीय शैक्षणिक शैलियाँ","Estilos académicos regionales","Styles académiques régionaux","علاقائی تعلیمی انداز"),
  gradingScales:L("سلالم التقدير","Grading scales","Not ölçekleri","评分标准","ग्रेडिंग स्केल","Escalas de calificación","Barèmes de notation","گریڈنگ اسکیلز"),
  accommodations:L("التسهيلات الأكاديمية","Academic accommodations","Akademik uyarlamalar","学业便利措施","शैक्षणिक सुविधाएँ","Adaptaciones académicas","Aménagements académiques","تعلیمی سہولیات"),
  alternativeDeadlines:L("المواعيد البديلة","Alternative deadlines","Alternatif son tarihler","替代截止日期","वैकल्पिक समय-सीमाएँ","Fechas límite alternativas","Échéances alternatives","متبادل آخری تاریخیں"),
  knowledgeBase:L("قاعدة المعرفة","Knowledge base","Bilgi tabanı","知识库","ज्ञान आधार","Base de conocimiento","Base de connaissances","علمی ذخیرہ"),
  organizationKnowledge:L("معرفة المؤسسة","Organization knowledge","Kurum bilgisi","组织知识","संगठन ज्ञान","Conocimiento de la organización","Connaissances de l'organisation","ادارے کا علم"),
  brandConfig:L("إعدادات الهوية","Brand configuration","Marka yapılandırması","品牌配置","ब्रांड कॉन्फ़िगरेशन","Configuración de marca","Configuration de marque","برانڈ ترتیب"),
  currencySettings:L("إعدادات العملات","Currency settings","Para birimi ayarları","货币设置","मुद्रा सेटिंग्स","Configuración de moneda","Paramètres de devise","کرنسی ترتیبات"),
  dataResidencyPolicies:L("سياسات استضافة البيانات","Data residency policies","Veri yerleşimi politikaları","数据驻留策略","डेटा रेज़िडेंसी नीतियाँ","Políticas de residencia de datos","Politiques de résidence des données","ڈیٹا رہائش پالیسیاں"),
  minorUserPolicies:L("سياسات المستخدمين القُصّر","Minor-user policies","Reşit olmayan kullanıcı politikaları","未成年用户策略","नाबालिग उपयोगकर्ता नीतियाँ","Políticas para menores","Politiques pour utilisateurs mineurs","نابالغ صارف پالیسیاں"),
  privacyPolicies:L("سياسات الخصوصية","Privacy policies","Gizlilik politikaları","隐私政策","गोपनीयता नीतियाँ","Políticas de privacidad","Politiques de confidentialité","رازداری پالیسیاں"),
  retentionPolicies:L("سياسات الاحتفاظ","Retention policies","Saklama politikaları","保留策略","प्रतिधारण नीतियाँ","Políticas de retención","Politiques de conservation","محفوظ رکھنے کی پالیسیاں"),
  backupPolicies:L("سياسات النسخ الاحتياطي","Backup policies","Yedekleme politikaları","备份策略","बैकअप नीतियाँ","Políticas de copia de seguridad","Politiques de sauvegarde","بیک اپ پالیسیاں"),
  backupRuns:L("عمليات النسخ الاحتياطي","Backup runs","Yedekleme çalışmaları","备份任务","बैकअप रन","Ejecuciones de copia de seguridad","Exécutions de sauvegarde","بیک اپ رنز"),
  migrationRuns:L("عمليات الترحيل","Migration runs","Taşıma çalışmaları","迁移任务","माइग्रेशन रन","Ejecuciones de migración","Exécutions de migration","مائیگریشن رنز"),
  rolloverRuns:L("عمليات الترحيل الدوري","Rollover runs","Devir çalışmaları","轮转任务","रोलओवर रन","Ejecuciones de renovación","Exécutions de bascule","رول اوور رنز"),
  deletionRequests:L("طلبات الحذف","Deletion requests","Silme talepleri","删除请求","हटाने के अनुरोध","Solicitudes de eliminación","Demandes de suppression","حذف کی درخواستیں"),
  recycleBin:L("سلة المحذوفات","Recycle bin","Geri dönüşüm kutusu","回收站","रीसायकल बिन","Papelera","Corbeille","ری سائیکل بن"),
  aiModels:L("نماذج الذكاء الاصطناعي","AI models","Yapay zekâ modelleri","AI 模型","AI मॉडल","Modelos de IA","Modèles d’IA","AI ماڈلز"),
  aiPrompts:L("تعليمات الذكاء الاصطناعي","AI prompts","Yapay zekâ istemleri","AI 提示词","AI प्रॉम्प्ट","Prompts de IA","Prompts IA","AI پرامپٹس"),
  aiEvaluations:L("تقييمات الذكاء الاصطناعي","AI evaluations","Yapay zekâ değerlendirmeleri","AI 评估","AI मूल्यांकन","Evaluaciones de IA","Évaluations IA","AI جائزے"),
  aiRoutingPolicies:L("سياسات توجيه الذكاء الاصطناعي","AI routing policies","Yapay zekâ yönlendirme politikaları","AI 路由策略","AI रूटिंग नीतियाँ","Políticas de enrutamiento de IA","Politiques de routage IA","AI روٹنگ پالیسیاں"),
  aiBudgets:L("ميزانيات الذكاء الاصطناعي","AI budgets","Yapay zekâ bütçeleri","AI 预算","AI बजट","Presupuestos de IA","Budgets IA","AI بجٹس"),
  aiAuditSamples:L("عينات تدقيق الذكاء الاصطناعي","AI audit samples","Yapay zekâ denetim örnekleri","AI 审计样本","AI ऑडिट नमूने","Muestras de auditoría de IA","Échantillons d’audit IA","AI آڈٹ نمونے"),
  integrationConfigs:L("إعدادات التكامل","Integration configurations","Entegrasyon yapılandırmaları","集成配置","इंटीग्रेशन कॉन्फ़िगरेशन","Configuraciones de integración","Configurations d’intégration","انٹیگریشن ترتیبات"),
  lmsConfigs:L("إعدادات LMS","LMS configurations","LMS yapılandırmaları","LMS 配置","LMS कॉन्फ़िगरेशन","Configuraciones LMS","Configurations LMS","LMS ترتیبات"),
  ssoConfigs:L("إعدادات SSO","SSO configurations","SSO yapılandırmaları","SSO 配置","SSO कॉन्फ़िगरेशन","Configuraciones SSO","Configurations SSO","SSO ترتیبات"),
  emailConfigs:L("إعدادات البريد","Email configurations","E-posta yapılandırmaları","邮件配置","ईमेल कॉन्फ़िगरेशन","Configuraciones de correo","Configurations e-mail","ای میل ترتیبات"),
  emailTemplates:L("قوالب البريد","Email templates","E-posta şablonları","邮件模板","ईमेल टेम्पलेट","Plantillas de correo","Modèles d’e-mail","ای میل ٹیمپلیٹس"),
  emailPreferences:L("تفضيلات البريد","Email preferences","E-posta tercihleri","邮件偏好","ईमेल प्राथमिकताएँ","Preferencias de correo","Préférences e-mail","ای میل ترجیحات"),
  externalTools:L("الأدوات الخارجية","External tools","Harici araçlar","外部工具","बाहरी उपकरण","Herramientas externas","Outils externes","بیرونی اوزار"),
  externalToolPolicies:L("سياسات الأدوات الخارجية","External-tool policies","Harici araç politikaları","外部工具策略","बाहरी उपकरण नीतियाँ","Políticas de herramientas externas","Politiques des outils externes","بیرونی اوزار کی پالیسیاں"),
  webhooks:L("خطافات الويب","Webhooks","Web kancaları","Webhooks","वेबहुक","Webhooks","Webhooks","ویب ہکس"),
  courseImports:L("استيراد المقررات","Course imports","Ders içe aktarımları","课程导入","कोर्स आयात","Importaciones de cursos","Imports de cours","کورس درآمد"),
  gradeImports:L("استيراد الدرجات","Grade imports","Not içe aktarımları","成绩导入","ग्रेड आयात","Importaciones de calificaciones","Imports de notes","گریڈ درآمد"),
  semanticIndexes:L("الفهارس الدلالية","Semantic indexes","Anlamsal dizinler","语义索引","सिमेंटिक इंडेक्स","Índices semánticos","Index sémantiques","معنوی اشاریے"),
  researchSources:L("مصادر البحث","Research sources","Araştırma kaynakları","研究来源","शोध स्रोत","Fuentes de investigación","Sources de recherche","تحقیقی ذرائع"),
  referenceLibrary:L("المكتبة المرجعية","Reference library","Kaynak kitaplığı","参考文献库","संदर्भ पुस्तकालय","Biblioteca de referencias","Bibliothèque de références","حوالہ لائبریری"),
  submissionAttempts:L("محاولات التسليم","Submission attempts","Teslim denemeleri","提交尝试","सबमिशन प्रयास","Intentos de entrega","Tentatives de remise","جمع کرانے کی کوششیں"),
  credentials:L("الشهادات الموثقة","Credentials","Yeterlilik belgeleri","凭证","प्रमाण-पत्र","Credenciales","Justificatifs","اسناد"),
  credentialPolicies:L("سياسات الشهادات","Credential policies","Yeterlilik politikaları","凭证策略","प्रमाण-पत्र नीतियाँ","Políticas de credenciales","Politiques des justificatifs","اسناد پالیسیاں"),
  portfolioItems:L("عناصر المحفظة","Portfolio items","Portföy öğeleri","作品集项目","पोर्टफोलियो आइटम","Elementos del portafolio","Éléments du portfolio","پورٹ فولیو آئٹمز"),
  portfolioPolicies:L("سياسات المحفظة","Portfolio policies","Portföy politikaları","作品集策略","पोर्टफोलियो नीतियाँ","Políticas de portafolio","Politiques du portfolio","پورٹ فولیو پالیسیاں"),
  challenges:L("التحديات","Challenges","Meydan okumalar","挑战","चुनौतियाँ","Retos","Défis","چیلنجز"),
  challengePolicies:L("سياسات التحديات","Challenge policies","Meydan okuma politikaları","挑战策略","चुनौती नीतियाँ","Políticas de retos","Politiques des défis","چیلنج پالیسیاں"),
  marketplaceItems:L("عناصر السوق","Marketplace items","Pazar yeri öğeleri","市场项目","मार्केटप्लेस आइटम","Elementos del marketplace","Éléments de la place de marché","مارکیٹ پلیس آئٹمز"),
  marketplacePolicies:L("سياسات السوق","Marketplace policies","Pazar yeri politikaları","市场策略","मार्केटप्लेस नीतियाँ","Políticas del marketplace","Politiques de la place de marché","مارکیٹ پلیس پالیسیاں"),
  nationalFrameworks:L("الأطر الوطنية","National frameworks","Ulusal çerçeveler","国家框架","राष्ट्रीय ढाँचे","Marcos nacionales","Cadres nationaux","قومی فریم ورکس"),
  accreditationSnapshots:L("لقطات الاعتماد","Accreditation snapshots","Akreditasyon anlık görüntüleri","认证快照","मान्यता स्नैपशॉट","Instantáneas de acreditación","Instantanés d’accréditation","ایکریڈیٹیشن اسنیپ شاٹس"),
  outcomeSamples:L("عينات المخرجات","Outcome samples","Çıktı örnekleri","成果样本","आउटकम नमूने","Muestras de resultados","Échantillons de résultats","نتائج کے نمونے"),
  institutionBenchmarks:L("المقارنات المؤسسية","Institution benchmarks","Kurum kıyaslamaları","机构基准","संस्थान बेंचमार्क","Referencias institucionales","Référentiels institutionnels","ادارہ جاتی بینچ مارکس"),
  curriculumMaps:L("خرائط المنهج","Curriculum maps","Müfredat haritaları","课程映射","पाठ्यक्रम मानचित्र","Mapas curriculares","Cartographies de programme","نصاب کے نقشے"),
  contracts:L("العقود","Contracts","Sözleşmeler","合同","अनुबंध","Contratos","Contrats","معاہدے"),
  entitlements:L("الاستحقاقات","Entitlements","Haklar","权益","अधिकार","Derechos de acceso","Droits d’accès","استحقاقات"),
  licenses:L("التراخيص","Licenses","Lisanslar","许可证","लाइसेंस","Licencias","Licences","لائسنس"),
  seatAssignments:L("تخصيص المقاعد","Seat assignments","Koltuk atamaları","席位分配","सीट आवंटन","Asignaciones de plazas","Attributions de sièges","سیٹ تفویض"),
  subscriptions:L("الاشتراكات","Subscriptions","Abonelikler","订阅","सदस्यताएँ","Suscripciones","Abonnements","سبسکرپشنز"),
  transactions:L("المعاملات","Transactions","İşlemler","交易","लेन-देन","Transacciones","Transactions","لین دین"),
  fraudRules:L("قواعد مكافحة الاحتيال","Fraud rules","Dolandırıcılık kuralları","反欺诈规则","धोखाधड़ी नियम","Reglas antifraude","Règles antifraude","فراڈ قواعد"),
  profitGuardrails:L("ضوابط التكلفة والربحية","Profit guardrails","Kârlılık sınırları","利润护栏","लाभ सुरक्षा सीमाएँ","Límites de rentabilidad","Garde-fous de rentabilité","منافع کی حدود"),
  salesLeads:L("فرص المبيعات","Sales leads","Satış fırsatları","销售线索","बिक्री लीड","Oportunidades de venta","Prospects commerciaux","سیلز لیڈز"),
  slaPolicies:L("سياسات مستوى الخدمة","SLA policies","SLA politikaları","SLA 策略","SLA नीतियाँ","Políticas SLA","Politiques SLA","SLA پالیسیاں"),
  supportEntitlements:L("استحقاقات الدعم","Support entitlements","Destek hakları","支持权益","सपोर्ट अधिकार","Derechos de soporte","Droits de support","سپورٹ استحقاقات"),
  securityReports:L("تقارير الأمن","Security reports","Güvenlik raporları","安全报告","सुरक्षा रिपोर्ट","Informes de seguridad","Rapports de sécurité","سیکیورٹی رپورٹس"),
  securityAlerts:L("تنبيهات الأمن","Security alerts","Güvenlik uyarıları","安全警报","सुरक्षा अलर्ट","Alertas de seguridad","Alertes de sécurité","سیکیورٹی الرٹس"),
  securityEventsConfig:L("إعداد أحداث الأمن","Security-event configuration","Güvenlik olayı yapılandırması","安全事件配置","सुरक्षा-इवेंट कॉन्फ़िगरेशन","Configuración de eventos de seguridad","Configuration des événements de sécurité","سیکیورٹی ایونٹ ترتیبات"),
  serviceIncidents:L("حوادث الخدمة","Service incidents","Hizmet olayları","服务事件","सेवा घटनाएँ","Incidentes de servicio","Incidents de service","سروس واقعات"),
  domainClaims:L("مطالبات النطاق","Domain claims","Alan adı talepleri","域名声明","डोमेन दावे","Reclamaciones de dominio","Revendications de domaine","ڈومین دعوے"),
  institutionVerifications:L("توثيق المؤسسات","Institution verifications","Kurum doğrulamaları","机构验证","संस्थान सत्यापन","Verificaciones institucionales","Vérifications d’établissement","ادارہ جاتی تصدیقات"),
  userReports:L("بلاغات المستخدمين","User reports","Kullanıcı bildirimleri","用户报告","उपयोगकर्ता रिपोर्ट","Reportes de usuarios","Signalements utilisateurs","صارف رپورٹس"),
  institutionFeedback:L("ملاحظات المؤسسة","Institution feedback","Kurum geri bildirimi","机构反馈","संस्थान प्रतिक्रिया","Comentarios institucionales","Retours de l’établissement","ادارے کی رائے"),
  publicTrustIndicators:L("مؤشرات الثقة العامة","Public trust indicators","Kamusal güven göstergeleri","公共信任指标","सार्वजनिक विश्वास संकेतक","Indicadores públicos de confianza","Indicateurs publics de confiance","عوامی اعتماد کے اشاریے"),
  ipPolicies:L("سياسات الملكية الفكرية","Intellectual-property policies","Fikri mülkiyet politikaları","知识产权策略","बौद्धिक संपदा नीतियाँ","Políticas de propiedad intelectual","Politiques de propriété intellectuelle","دانشورانہ ملکیت پالیسیاں"),
  systemConfig:L("إعدادات النظام","System configuration","Sistem yapılandırması","系统配置","सिस्टम कॉन्फ़िगरेशन","Configuración del sistema","Configuration système","سسٹم ترتیب"),
  notificationRules:L("قواعد التنبيه","Notification rules","Bildirim kuralları","通知规则","सूचना नियम","Reglas de notificación","Règles de notification","اطلاعی قواعد"),
  announcements:L("الإعلانات","Announcements","Duyurular","公告","घोषणाएँ","Anuncios","Annonces","اعلانات"),
  announcementsAudit:L("تدقيق الإعلانات","Announcements audit","Duyuru denetimi","公告审计","घोषणा ऑडिट","Auditoría de anuncios","Audit des annonces","اعلانات آڈٹ"),
  dataExports:L("تصدير البيانات","Data exports","Veri dışa aktarımları","数据导出","डेटा निर्यात","Exportaciones de datos","Exports de données","ڈیٹا برآمد"),
};

const CATEGORY_DESCRIPTIONS: Record<string, Localized> = {
  institution:L("إدارة بنية المؤسسة وسجلاتها ضمن صلاحيات واضحة وتاريخ تغييرات قابل للتدقيق.","Manage institutional structure and records with scoped permissions and auditable history.","Kurum yapısını ve kayıtlarını kapsamlı yetkiler ve denetlenebilir geçmişle yönetin.","以明确权限和可审计历史管理机构结构与记录。","सीमित अनुमतियों और ऑडिट योग्य इतिहास के साथ संस्थागत संरचना व रिकॉर्ड प्रबंधित करें।","Gestiona la estructura y los registros institucionales con permisos acotados e historial auditable.","Gérez la structure et les dossiers institutionnels avec des droits délimités et un historique auditable.","واضح اختیارات اور قابلِ آڈٹ تاریخ کے ساتھ ادارہ جاتی ساخت اور ریکارڈ سنبھالیں۔"),
  academic:L("إدارة بيانات العمل الأكاديمي ومصادره وتسليماته دون افتراضات أو أدلة مختلقة.","Manage academic-work data, sources, and submissions without invented assumptions or evidence.","Akademik çalışma verilerini, kaynakları ve teslimleri uydurma varsayım veya kanıt olmadan yönetin.","管理学术工作数据、来源与提交，不引入虚构假设或证据。","शैक्षणिक कार्य डेटा, स्रोत और सबमिशन बिना गढ़ी धारणाओं या प्रमाण के प्रबंधित करें।","Gestiona datos académicos, fuentes y entregas sin suposiciones ni evidencias inventadas.","Gérez les données académiques, les sources et les remises sans hypothèses ni preuves inventées.","تعلیمی کام کے ڈیٹا، ذرائع اور جمع کرانے کو فرضی دعووں یا ثبوت کے بغیر سنبھالیں۔"),
  governance:L("حوكمة السياسات والضوابط والإصدارات مع أثر تدقيق وتغييرات قابلة للتتبع.","Govern policies, controls, and versions with an auditable, traceable change history.","Politikaları, kontrolleri ve sürümleri denetlenebilir ve izlenebilir değişiklik geçmişiyle yönetin.","通过可审计、可追踪的变更历史治理策略、控制与版本。","नीतियों, नियंत्रणों और संस्करणों को ऑडिट योग्य व ट्रेस करने योग्य इतिहास के साथ संचालित करें।","Gobierna políticas, controles y versiones con historial de cambios auditable y trazable.","Gouvernez politiques, contrôles et versions avec un historique des changements traçable et auditable.","پالیسیوں، کنٹرولز اور ورژنز کو قابلِ آڈٹ اور قابلِ سراغ تبدیلیوں کے ساتھ چلائیں۔"),
  ai:L("إدارة نماذج الذكاء الاصطناعي وتوجيهها وتقييمها وتكلفتها ضمن حواجز جودة وأمان.","Manage AI models, routing, evaluations, and cost within quality and safety guardrails.","Yapay zekâ modellerini, yönlendirmeyi, değerlendirmeleri ve maliyeti kalite ve güvenlik sınırlarıyla yönetin.","在质量与安全护栏内管理 AI 模型、路由、评估与成本。","गुणवत्ता और सुरक्षा सीमाओं के भीतर AI मॉडल, रूटिंग, मूल्यांकन और लागत प्रबंधित करें।","Gestiona modelos de IA, enrutamiento, evaluaciones y coste con límites de calidad y seguridad.","Gérez modèles IA, routage, évaluations et coûts avec des garde-fous de qualité et de sécurité.","معیار اور حفاظت کی حدود کے اندر AI ماڈلز، روٹنگ، جائزے اور لاگت سنبھالیں۔"),
  integrations:L("إدارة الاتصالات والموصلات الخارجية مع أسرار خارج قاعدة البيانات وصلاحيات محددة.","Manage external connections and adapters with scoped access and secrets kept outside application data.","Harici bağlantı ve adaptörleri kapsamlı erişimle, sırları uygulama verisinin dışında tutarak yönetin.","以范围化访问管理外部连接与适配器，并将密钥保存在应用数据之外。","सीमित एक्सेस के साथ बाहरी कनेक्शन/एडाप्टर प्रबंधित करें और सीक्रेट्स को ऐप डेटा से बाहर रखें।","Gestiona conexiones y adaptadores externos con acceso limitado y secretos fuera de los datos de la aplicación.","Gérez connexions et adaptateurs externes avec accès limité et secrets hors des données applicatives.","محدود رسائی کے ساتھ بیرونی کنکشنز/اڈاپٹرز سنبھالیں اور راز ایپ ڈیٹا سے باہر رکھیں۔"),
  lifecycle:L("إدارة دورة حياة البيانات من النسخ والترحيل إلى الاستعادة والحذف والتصدير.","Manage the data lifecycle from backup and migration through restore, deletion, and export.","Yedekleme ve taşımadan geri yükleme, silme ve dışa aktarmaya kadar veri yaşam döngüsünü yönetin.","管理从备份、迁移到恢复、删除和导出的数据生命周期。","बैकअप व माइग्रेशन से पुनर्स्थापना, हटाने और निर्यात तक डेटा जीवनचक्र प्रबंधित करें।","Gestiona el ciclo de vida de datos desde copias y migraciones hasta restauración, eliminación y exportación.","Gérez le cycle de vie des données, de la sauvegarde et migration à la restauration, suppression et export.","بیک اپ اور مائیگریشن سے بحالی، حذف اور برآمد تک ڈیٹا لائف سائیکل سنبھالیں۔"),
  commercial:L("إدارة الاستحقاقات والتراخيص والمدفوعات والتكلفة مع ضوابط مالية قابلة للتدقيق.","Manage entitlements, licensing, payments, and cost with auditable commercial controls.","Hakları, lisansları, ödemeleri ve maliyeti denetlenebilir ticari kontrollerle yönetin.","通过可审计的商业控制管理权益、许可、支付与成本。","ऑडिट योग्य व्यावसायिक नियंत्रणों के साथ अधिकार, लाइसेंस, भुगतान और लागत प्रबंधित करें।","Gestiona derechos, licencias, pagos y costes con controles comerciales auditables.","Gérez droits, licences, paiements et coûts avec des contrôles commerciaux auditables.","قابلِ آڈٹ تجارتی کنٹرولز کے ساتھ استحقاقات، لائسنس، ادائیگیاں اور لاگت سنبھالیں۔"),
  trust:L("إدارة الأمن والثقة والتحقق والبلاغات مع أقل قدر ضروري من البيانات الحساسة.","Manage security, trust, verification, and reports while minimizing sensitive-data exposure.","Güvenlik, güven, doğrulama ve bildirimleri hassas veri maruziyetini en aza indirerek yönetin.","在尽量减少敏感数据暴露的前提下管理安全、信任、验证与报告。","संवेदनशील डेटा एक्सपोज़र न्यूनतम रखते हुए सुरक्षा, विश्वास, सत्यापन और रिपोर्ट प्रबंधित करें।","Gestiona seguridad, confianza, verificación y reportes minimizando la exposición de datos sensibles.","Gérez sécurité, confiance, vérification et signalements en minimisant l’exposition des données sensibles.","حساس ڈیٹا کی نمائش کم رکھتے ہوئے سیکیورٹی، اعتماد، تصدیق اور رپورٹس سنبھالیں۔"),
  network:L("إدارة طبقة الشبكة الأكاديمية: الشهادات والمحافظ والتحديات والأطر والمقارنات.","Manage the academic network layer: credentials, portfolios, challenges, frameworks, and benchmarks.","Akademik ağ katmanını yönetin: belgeler, portföyler, meydan okumalar, çerçeveler ve kıyaslamalar.","管理学术网络层：凭证、作品集、挑战、框架与基准。","शैक्षणिक नेटवर्क परत प्रबंधित करें: प्रमाण-पत्र, पोर्टफोलियो, चुनौतियाँ, ढाँचे और बेंचमार्क।","Gestiona la capa de red académica: credenciales, portafolios, retos, marcos y referencias.","Gérez la couche de réseau académique : justificatifs, portfolios, défis, cadres et référentiels.","تعلیمی نیٹ ورک لیئر سنبھالیں: اسناد، پورٹ فولیوز، چیلنجز، فریم ورکس اور بینچ مارکس۔"),
};

const STATUS_PARTS: Record<string, Localized> = {
  not:L("غير","Not","Değil","未","नहीं","No","Non","نہیں"), started:L("بدأ","Started","Başladı","开始","शुरू","Iniciado","Commencé","شروع"), in:L("قيد","In","İçinde","中","में","En","En","میں"), progress:L("التقدم","Progress","İlerleme","进度","प्रगति","progreso","progression","پیش رفت"), revision:L("مراجعة","Revision","Revizyon","修订","संशोधन","revisión","révision","نظرثانی"), evidenced:L("مدعوم بدليل","Evidenced","Kanıtlı","有证据","प्रमाणित","con evidencia","étayé","ثبوت شدہ"), user:L("المستخدم","User","Kullanıcı","用户","उपयोगकर्ता","usuario","utilisateur","صارف"), source:L("مصدر","Source","Kaynak","来源","स्रोत","fuente","source","ماخذ"), claim:L("ادعاء","Claim","İddia","主张","दावा","Afirmación","Affirmation","دعویٰ"), note:L("ملاحظة","Note","Not","备注","नोट","Nota","Note","نوٹ"), code:L("كود","Code","Kod","代码","कोड","código","code","کوڈ"), decision:L("قرار","Decision","Karar","决策","निर्णय","decisión","décision","فیصلہ"), chart:L("رسم","Chart","Grafik","图表","चार्ट","gráfico","graphique","چارٹ"), calculation:L("حساب","Calculation","Hesaplama","计算","गणना","cálculo","calcul","حساب"), other:L("أخرى","Other","Diğer","其他","अन्य","otro","autre","دیگر"), human:L("بشري","Human","İnsan","人工","मानवीय","humano","humain","انسانی"), account:L("الحساب","Account","Hesap","账户","खाता","Cuenta","Compte","اکاؤنٹ"), academic:L("أكاديمي","Academic","Akademik","学术","शैक्षणिक","Académico","Académique","تعلیمی"), billing:L("الفوترة","Billing","Faturalama","账单","बिलिंग","Facturación","Facturation","بلنگ"), technical:L("تقني","Technical","Teknik","技术","तकनीकी","Técnico","Technique","تکنیکی"), security:L("الأمان","Security","Güvenlik","安全","सुरक्षा","Seguridad","Sécurité","سیکیورٹی"), normal:L("عادي","Normal","Normal","普通","सामान्य","Normal","Normal","عام"), important:L("مهم","Important","Önemli","重要","महत्वपूर्ण","Importante","Important","اہم"), critical:L("حرج","Critical","Kritik","严重","गंभीर","Crítico","Critique","انتہائی اہم"), warning:L("تنبيه","Warning","Uyarı","警告","चेतावनी","Advertencia","Avertissement","تنبیہ"), pass:L("ناجح","Pass","Başarılı","通过","उत्तीर्ण","Correcto","Validé","کامیاب"), partial:L("جزئي","Partial","Kısmi","部分","आंशिक","Parcial","Partiel","جزوی"), upcoming:L("قادم","Upcoming","Yaklaşan","即将到来","आगामी","Próximo","À venir","آنے والا"), unverified:L("غير موثق","Unverified","Doğrulanmadı","未验证","असत्यापित","Sin verificar","Non vérifié","غیر تصدیق شدہ"),
  project:L("مشروع","Project","Proje","项目","प्रोजेक्ट","Proyecto","Projet","پروجیکٹ"), passport:L("الجواز الأكاديمي","Passport","Pasaport","护照","पासपोर्ट","Pasaporte","Passeport","پاسپورٹ"), portfolio:L("المحفظة","Portfolio","Portföy","作品集","पोर्टफोलियो","Portafolio","Portfolio","پورٹ فولیو"), credential:L("اعتماد","Credential","Belge","凭证","प्रमाण-पत्र","Credencial","Justificatif","سند"), self:L("ذاتي","Self","Kendi","自我","स्वयं","Propio","Personnel","خود"),
  accepted:L("مقبول","Accepted","Kabul edildi","已接受","स्वीकृत","Aceptado","Accepté","قبول شدہ"), acknowledged:L("تم الإقرار","Acknowledged","Onaylandı","已确认","स्वीकृत","Confirmado","Pris en compte","تسلیم شدہ"), active:L("نشط","Active","Etkin","启用","सक्रिय","Activo","Actif","فعال"), approved:L("معتمد","Approved","Onaylı","已批准","अनुमोदित","Aprobado","Approuvé","منظور شدہ"), archived:L("مؤرشف","Archived","Arşivlendi","已归档","संग्रहीत","Archivado","Archivé","محفوظ شدہ"), blocked:L("محظور","Blocked","Engellendi","已阻止","अवरुद्ध","Bloqueado","Bloqué","مسدود"), by:L("بسبب","by","nedeniyle","因","द्वारा","por","par","بسبب"), retention:L("الاحتفاظ","retention","saklama","保留","प्रतिधारण","retención","conservation","محفوظ رکھنے"), cancelled:L("ملغى","Cancelled","İptal edildi","已取消","रद्द","Cancelado","Annulé","منسوخ"), chargeback:L("استرداد عكسي","Chargeback","Ters ibraz","拒付","चार्जबैक","Contracargo","Rétrofacturation","چارج بیک"), closed:L("مغلق","Closed","Kapalı","已关闭","बंद","Cerrado","Fermé","بند"), completed:L("مكتمل","Completed","Tamamlandı","已完成","पूर्ण","Completado","Terminé","مکمل"), configured:L("مهيأ","Configured","Yapılandırıldı","已配置","कॉन्फ़िगर","Configurado","Configuré","ترتیب شدہ"), connected:L("متصل","Connected","Bağlı","已连接","कनेक्टेड","Conectado","Connecté","منسلک"), deleted:L("محذوف","Deleted","Silindi","已删除","हटाया गया","Eliminado","Supprimé","حذف شدہ"), disabled:L("معطل","Disabled","Devre dışı","已停用","अक्षम","Deshabilitado","Désactivé","غیر فعال"), draft:L("مسودة","Draft","Taslak","草稿","मसौदा","Borrador","Brouillon","مسودہ"), error:L("خطأ","Error","Hata","错误","त्रुटि","Error","Erreur","خرابی"), escalated:L("مصعّد","Escalated","Yükseltildi","已升级","एस्केलेटेड","Escalado","Escaladé","اعلیٰ سطح پر بھیجا گیا"), expired:L("منتهي","Expired","Süresi doldu","已过期","समाप्त","Expirado","Expiré","میعاد ختم"), exported:L("تم التصدير","Exported","Dışa aktarıldı","已导出","निर्यातित","Exportado","Exporté","برآمد شدہ"), failed:L("فشل","Failed","Başarısız","失败","विफल","Fallido","Échec","ناکام"), grace:L("مهلة","Grace","Ek süre","宽限","ग्रेस","Gracia","Délai de grâce","مہلت"), period:L("فترة","period","dönemi","期","अवधि","período","période","مدت"), hidden:L("مخفي","Hidden","Gizli","已隐藏","छिपा हुआ","Oculto","Masqué","پوشیدہ"), identified:L("تم التحديد","Identified","Belirlendi","已识别","पहचाना गया","Identificado","Identifié","شناخت شدہ"), inactive:L("غير نشط","Inactive","Etkin değil","未启用","निष्क्रिय","Inactivo","Inactif","غیر فعال"), inbox:L("الوارد","Inbox","Gelen kutusu","收件箱","इनबॉक्स","Bandeja de entrada","Boîte de réception","ان باکس"), institution:L("مؤسسة","Institution","Kurum","机构","संस्थान","Institución","Établissement","ادارہ"), investigating:L("قيد التحقيق","Investigating","İnceleniyor","调查中","जाँच जारी","Investigando","En cours d’enquête","زیرِ تفتیش"), invited:L("مدعو","Invited","Davet edildi","已邀请","आमंत्रित","Invitado","Invité","مدعو"), issued:L("مُصدر","Issued","Düzenlendi","已签发","जारी","Emitido","Émis","جاری شدہ"), locked:L("مقفل","Locked","Kilitli","已锁定","लॉक्ड","Bloqueado","Verrouillé","مقفل"), lost:L("مفقود","Lost","Kaybedildi","已丢失","खोया","Perdido","Perdu","کھویا ہوا"), monitoring:L("تحت المراقبة","Monitoring","İzleniyor","监控中","निगरानी","Monitoreando","Surveillance","نگرانی میں"), needs:L("يحتاج","Needs","Gerekiyor","需要","आवश्यक","Requiere","Nécessite","درکار"), review:L("مراجعة","Review","İnceleme","审核","समीक्षा","Revisión","Révision","جائزہ"), new:L("جديد","New","Yeni","新建","नया","Nuevo","Nouveau","نیا"), open:L("مفتوح","Open","Açık","开放","खुला","Abierto","Ouvert","کھلا"), paid:L("مدفوع","Paid","Ödendi","已支付","भुगतान किया","Pagado","Payé","ادا شدہ"), passed:L("ناجح","Passed","Geçti","已通过","उत्तीर्ण","Aprobado","Réussi","کامیاب"), past:L("متجاوز","Past","Geçmiş","逾期","पिछला","Vencido","Passé","گزشتہ"), due:L("الاستحقاق","due","vade","到期","देय","vencimiento","échéance","واجب الادا"), paused:L("متوقف مؤقتًا","Paused","Duraklatıldı","已暂停","रुका हुआ","Pausado","En pause","عارضی طور پر رکا"), pending:L("قيد الانتظار","Pending","Bekliyor","待处理","लंबित","Pendiente","En attente","زیرِ انتظار"), verification:L("تحقق","verification","doğrulama","验证","सत्यापन","verificación","vérification","تصدیق"), planned:L("مخطط","Planned","Planlandı","已计划","नियोजित","Planificado","Planifié","منصوبہ بند"), private:L("خاص","Private","Özel","私有","निजी","Privado","Privé","نجی"), processing:L("قيد المعالجة","Processing","İşleniyor","处理中","प्रसंस्करण","Procesando","Traitement","عمل جاری"), proposal:L("عرض","Proposal","Teklif","提案","प्रस्ताव","Propuesta","Proposition","تجویز"), public:L("عام","Public","Genel","公开","सार्वजनिक","Público","Public","عوامی"), published:L("منشور","Published","Yayınlandı","已发布","प्रकाशित","Publicado","Publié","شائع شدہ"), purged:L("محذوف نهائيًا","Purged","Kalıcı silindi","已清除","स्थायी रूप से हटाया","Purgado","Purgé","مکمل حذف"), qualified:L("مؤهل","Qualified","Nitelikli","已合格","योग्य","Cualificado","Qualifié","اہل"), queued:L("في الطابور","Queued","Kuyrukta","排队中","कतार में","En cola","En file","قطار میں"), reading:L("قيد القراءة","Reading","Okunuyor","阅读中","पढ़ना","Leyendo","Lecture","پڑھا جا رہا"), ready:L("جاهز","Ready","Hazır","就绪","तैयार","Listo","Prêt","تیار"), recorded:L("مسجل","Recorded","Kaydedildi","已记录","दर्ज","Registrado","Enregistré","ریکارڈ شدہ"), refunded:L("مسترد ماليًا","Refunded","İade edildi","已退款","रिफंड किया","Reembolsado","Remboursé","رقم واپس"), rejected:L("مرفوض","Rejected","Reddedildi","已拒绝","अस्वीकृत","Rechazado","Rejeté","مسترد"), released:L("مُتاح","Released","Yayınlandı","已发布","जारी","Liberado","Diffusé","جاری"), requested:L("مطلوب","Requested","Talep edildi","已请求","अनुरोधित","Solicitado","Demandé","درخواست شدہ"), resolved:L("محلول","Resolved","Çözüldü","已解决","समाधान हुआ","Resuelto","Résolu","حل شدہ"), restored:L("مستعاد","Restored","Geri yüklendi","已恢复","पुनर्स्थापित","Restaurado","Restauré","بحال شدہ"), retired:L("متقاعد","Retired","Kullanımdan kaldırıldı","已退役","सेवानिवृत्त","Retirado","Retiré","ریٹائرڈ"), retiring:L("قيد الإيقاف","Retiring","Kaldırılıyor","退役中","सेवानिवृत्त हो रहा","Retirándose","Retrait en cours","ریٹائر کیا جا رہا"), returned:L("مُعاد","Returned","İade edildi","已退回","वापस किया","Devuelto","Retourné","واپس"), reviewed:L("تمت المراجعة","Reviewed","İncelendi","已审核","समीक्षित","Revisado","Révisé","جائزہ مکمل"), revoked:L("ملغي الصلاحية","Revoked","İptal edildi","已撤销","निरस्त","Revocado","Révoqué","منسوخ"), running:L("قيد التشغيل","Running","Çalışıyor","运行中","चल रहा","En ejecución","En cours","چل رہا"), scheduled:L("مجدول","Scheduled","Planlandı","已排期","निर्धारित","Programado","Planifié","شیڈول شدہ"), sent:L("مرسل","Sent","Gönderildi","已发送","भेजा गया","Enviado","Envoyé","بھیجا گیا"), shared:L("مشترك","Shared","Paylaşıldı","已共享","साझा","Compartido","Partagé","شیئر شدہ"), stale:L("بحاجة لتحديث","Stale","Güncel değil","已过时","पुराना","Desactualizado","Obsolète","پرانا"), submitted:L("تم التسليم","Submitted","Teslim edildi","已提交","जमा किया","Entregado","Soumis","جمع شدہ"), superseded:L("مستبدل","Superseded","Yerine yenisi geçti","已取代","प्रतिस्थापित","Sustituido","Remplacé","متبادل ہو چکا"), suspended:L("موقوف","Suspended","Askıya alındı","已暂停","निलंबित","Suspendido","Suspendu","معطل"), terminated:L("منتهي","Terminated","Sonlandırıldı","已终止","समाप्त","Terminado","Résilié","ختم"), triage:L("فرز أولي","Triage","Ön değerlendirme","分诊","प्रारंभिक छँटाई","Triaje","Triage","ابتدائی جانچ"), trialing:L("تجريبي","Trialing","Deneme","试用中","परीक्षण","En prueba","En essai","آزمائشی"), verified:L("موثق","Verified","Doğrulandı","已验证","सत्यापित","Verificado","Vérifié","تصدیق شدہ"), withdrawn:L("مسحوب","Withdrawn","Geri çekildi","已撤回","वापस लिया","Retirado","Retiré","واپس لیا گیا"), won:L("مكتسب","Won","Kazanıldı","已赢得","जीता","Ganado","Gagné","جیتا ہوا"),
};

export function platformResourceLabel(key:string, locale:LocaleCode, fallback?:string):string {
  return RESOURCE_LABELS[key]?.[locale] || RESOURCE_LABELS[key]?.en || fallback || humanizeKey(key);
}

export function platformResourceDescription(category:string, locale:LocaleCode):string {
  return CATEGORY_DESCRIPTIONS[category]?.[locale] || CATEGORY_DESCRIPTIONS.governance[locale];
}

// Arabic-only display fallbacks so raw enum words (job types, states) never show as English in the Arabic UI.
const STATUS_FULL_AR: Record<string,string> = {
  project_compile:"تحليل كراسة التكليف", assignment_compile:"تحليل التكليف", project_export:"تصدير المشروع",
  course_archive_export:"تصدير أرشيف المقرر", roster_sync:"مزامنة القوائم", viva_report:"تقرير المناقشة",
};
const STATUS_PART_AR: Record<string,string> = {
  compile:"تحليل", export:"تصدير", course:"المقرر", archive:"أرشيف", roster:"القوائم", sync:"مزامنة",
  assignment:"التكليف", viva:"المناقشة", report:"تقرير", backup:"نسخ احتياطي", restore:"استعادة", full:"كامل",
  global:"عام", production:"إنتاج", staging:"اختبار", true:"نعم", false:"لا", ok:"سليم", admin:"مدير", user:"مستخدم",
  professor:"أستاذ", student:"طالب", teaching:"مساعد", assistant:"تدريس", university:"جامعة", free:"مجاني",
  preview:"معاينة", allow:"سماح", deny:"رفض", step:"تحقق", up:"إضافي", shared:"مشترك", device:"جهاز", rapid:"سريع",
  signup:"تسجيل", disposable:"مؤقت", email:"بريد", vpn:"VPN", detected:"مكتشف",
};
export function platformStatusLabel(status:string, locale:LocaleCode):string {
  if (!status) return "—";
  if (locale === "ar" && STATUS_FULL_AR[status]) return STATUS_FULL_AR[status];
  const tokens = status.toLowerCase().split(/[_\s-]+/).filter(Boolean);
  const translated = tokens.map((part) => STATUS_PARTS[part]?.[locale] || (locale === "ar" ? STATUS_PART_AR[part] : "") || title(part));
  return locale === "zh" ? translated.join("") : translated.join(" ");
}

export const runtimeEnumLabel = platformStatusLabel;

// أسماء حقول السجلات كما تُعرض في الواجهة العربية؛ المفتاح نفسه يبقى في البيانات وحدها.
const FIELD_AR: Record<string,string> = {
  academic:"أكاديمي", accentColor:"اللون الثانوي", action:"الإجراء", aggregation:"التجميع", aiBudgetId:"ميزانية الذكاء الاصطناعي",
  aiGeneratedTerms:"مصطلحات مولّدة بالذكاء الاصطناعي", alias:"الاسم المختصر", allowedActions:"الإجراءات المسموحة", allowedCountries:"الدول المسموحة",
  allowedTasks:"المهام المسموحة", amount:"المبلغ", analyticsMode:"نوع التحليلات", announcementId:"الإعلان", approvalRequired:"يلزم اعتماد",
  assignedAt:"تاريخ التخصيص", assignmentId:"التكليف", attemptNumber:"رقم المحاولة", audience:"الجمهور", audienceCount:"عدد المستلمين",
  authors:"المؤلفون", availabilityTarget:"مستوى التوفر المطلوب", bands:"الشرائح", baseUrl:"العنوان الأساسي", billingModel:"نموذج الفوترة", body:"النص",
  brief:"الملخص", budgetClass:"فئة الميزانية", capabilities:"القدرات", category:"الفئة", challengeTerms:"شروط التحدي", channel:"القناة",
  channels:"القنوات", citationDefaults:"إعدادات التوثيق", cloneCourses:"نسخ المقررات", cloneTemplates:"نسخ القوالب", code:"الرمز",
  cohortThreshold:"الحد الأدنى للمجموعة", college:"الكلية", collegeId:"الكلية", components:"المكوّنات", contact:"جهة التواصل",
  contactRef:"مرجع التواصل", content:"المحتوى", contractId:"العقد", country:"الدولة", courseId:"المقرر", courseIds:"المقررات", creatorId:"المنشئ",
  credentialEnvKey:"موضع بيانات الاتصال", credentialRef:"مرجع بيانات الاتصال", credits:"الوحدات", critical:"حرج", currency:"العملة",
  currentPeriodEnd:"نهاية الفترة الحالية", dataBoundary:"حدود البيانات", dataUse:"استخدام البيانات", days:"الأيام", deadline:"الموعد النهائي",
  defaultVisibility:"الظهور الافتراضي", deliveredCount:"عدد ما وصل", departmentId:"القسم", description:"الوصف", documentCount:"عدد المستندات",
  doi:"معرّف DOI", domain:"النطاق", edges:"الروابط", eligibility:"شروط الأهلية", endDate:"تاريخ النهاية", endpoint:"عنوان الخدمة", endsAt:"ينتهي في",
  enforcement:"طريقة التطبيق", entitlementSetId:"مجموعة الاستحقاق", event:"الحدث", eventType:"نوع الحدث", events:"الأحداث", evidenceIds:"الأدلة",
  evidenceRef:"مرجع الدليل", evidenceRefs:"مراجع الأدلة", evidenceRequirements:"الأدلة المطلوبة", examEnd:"نهاية الاختبارات",
  examStart:"بداية الاختبارات", expiresAt:"تنتهي الصلاحية في", expiresInDays:"أيام الصلاحية", exportRequested:"طُلب التصدير",
  externalCourseId:"المقرر في النظام الخارجي", externalCrmRef:"المرجع في نظام العملاء", externalId:"المعرّف الخارجي", fallbackPriority:"ترتيب البديل",
  feature:"الميزة", features:"المزايا", finding:"النتيجة", footer:"التذييل", format:"الصيغة", frequency:"التكرار", fromTermId:"من الفصل",
  fromVersion:"من الإصدار", graceEndsAt:"نهاية المهلة", graduationMode:"نوع التخرج", hardAction:"إجراء الحد الأقصى", hardLimit:"الحد الأقصى",
  holidays:"العطل", hostingMode:"نوع الاستضافة", hours:"الساعات", humanApproval:"اعتماد بشري", indexingAllowed:"يُسمح بالفهرسة",
  institutionConsent:"موافقة المؤسسة", institutionId:"المؤسسة", institutionName:"اسم المؤسسة", institutionOverride:"استثناء المؤسسة",
  ipTerms:"شروط الملكية الفكرية", issuer:"جهة الإصدار", key:"المفتاح", kind:"النوع", license:"الترخيص", licenseId:"الترخيص", licenses:"التراخيص",
  limits:"الحدود", locale:"اللغة", lockedAt:"أُقفل في", logoUrl:"رابط الشعار", maintenanceMode:"وضع الصيانة", marketing:"التسويق",
  maxAiCost:"أعلى كلفة للذكاء الاصطناعي", message:"الرسالة", method:"الطريقة", metric:"المؤشر", metrics:"المؤشرات", migrationId:"عملية الترحيل",
  milestones:"المراحل", minimumAge:"أقل عمر", minimumCohortSize:"أقل حجم للمجموعة", mode:"الوضع", modelAlias:"النموذج", moderation:"الإشراف",
  monthlyBudget:"الميزانية الشهرية", monthlyBudgetUsd:"الميزانية الشهرية بالدولار", name:"الاسم", nodes:"العناصر", notifyRoles:"من يُبلَّغ",
  occurredAt:"وقع في", organization:"الجهة", outcomes:"المخرجات", owner:"المالك", ownerId:"المالك", parentalConsent:"موافقة ولي الأمر",
  period:"الفترة", plan:"الباقة", premiumCapacity:"السعة الإضافية", price:"السعر", primaryColor:"اللون الأساسي", priority:"الأولوية",
  privacyClass:"درجة الخصوصية", privateAiGateway:"بوابة ذكاء خاصة", programId:"البرنامج", programOutcomeId:"مخرج البرنامج", projectId:"المشروع",
  promptId:"التعليمات", promptVersion:"إصدار التعليمات", provider:"المزوّد", providerAllowlist:"المزوّدون المسموحون", providerRef:"مرجع المزوّد",
  provisioningMode:"طريقة إنشاء الحسابات", publishAt:"موعد النشر", purgeAt:"موعد الحذف النهائي", quality:"الجودة", qualityFloor:"أقل جودة مقبولة",
  quietHours:"ساعات الهدوء", readOnlyMode:"القراءة فقط", reason:"السبب", recordId:"السجل", refunds:"المبالغ المستردة", region:"المنطقة",
  requestedBy:"مقدّم الطلب", resolvedAt:"حُلّ في", resource:"المورد", responseTargets:"أزمنة الاستجابة", restoreTestFrequency:"تكرار اختبار الاستعادة",
  retention:"مدة الاحتفاظ", retentionDays:"أيام الاحتفاظ", retentionReason:"سبب الاحتفاظ", reviewer:"المراجع", reviewerId:"المراجع",
  risk:"درجة الخطورة", role:"الدور", roles:"الأدوار", runId:"التشغيل", sampleRefs:"مراجع العينات", scope:"النطاق", scopes:"النطاقات",
  seatLimit:"حد المقاعد", sectionId:"الشعبة", sender:"المرسل", severity:"الشدة", sharingDefaults:"إعدادات المشاركة", signal:"المؤشر",
  signingSecretEnvKey:"موضع مفتاح التوقيع", skills:"المهارات", snapshot:"اللقطة", snapshotRef:"مرجع اللقطة", softAction:"إجراء حد التنبيه",
  softLimit:"حد التنبيه", softLimitPct:"نسبة حد التنبيه", source:"المصدر", sourceRef:"مرجع المصدر", sovereignRequired:"استضافة محلية مطلوبة",
  stage:"المرحلة", startDate:"تاريخ البداية", startedAt:"بدأ في", startsAt:"يبدأ في", studentConsent:"موافقة الطالب", studentOwnership:"ملكية الطالب",
  subject:"الموضوع", subjectUserId:"المستخدم المعني", submittedAt:"سُلّم في", suite:"مجموعة الاختبار", summary:"الملخص", supportEmail:"بريد الدعم",
  syncMode:"طريقة المزامنة", tags:"الوسوم", targetId:"الهدف", targetPath:"الصفحة المقصودة", targetRef:"مرجع الهدف", task:"المهمة",
  taxMode:"طريقة الضريبة", templateId:"القالب", terminology:"المصطلحات", testSuiteId:"مجموعة الاختبار", threshold:"حد التنبيه", tier:"المستوى",
  timezone:"المنطقة الزمنية", title:"العنوان", toTermId:"إلى الفصل", toVersion:"إلى الإصدار", toolId:"الأداة", type:"النوع", uploadLimits:"حدود الرفع",
  url:"الرابط", userId:"المستخدم", value:"القيمة", verification:"التحقق", verificationCode:"رمز التحقق", verificationMethod:"طريقة التحقق",
  verificationRef:"مرجع التحقق", verifiedAt:"تاريخ التحقق", version:"الإصدار", visibility:"الظهور", watermark:"العلامة المائية",
  workerProfile:"إعداد التشغيل", year:"السنة",
};
export function platformFieldLabel(key:string, locale:LocaleCode):string {
  return (locale === "ar" && FIELD_AR[key]) || humanizeKey(key);
}

function title(value:string):string {
  return value.replace(/([a-z])([A-Z])/g,"$1 $2").replace(/[_-]+/g," ").replace(/\b\w/g,(c)=>c.toUpperCase());
}

function humanizeKey(key:string):string { return title(key); }
