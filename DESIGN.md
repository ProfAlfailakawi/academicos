---
name: AcademicOS
description: منصة أكاديمية متعددة اللغات (العربية RTL أصل) بهوية «دفتر الأدلة» — حبر نيلي وختم زنجفري على ورق هادئ. React 19 + Tailwind v4 (@theme في src/index.css)، الوضع الليلي بصنف .dark على html.
colors: {
  bg: "#edf0f6", panel: "#fcfdff", panel-2: "#e6eaf3", panel-3: "#dce2ef", ink: "#131a33",
  muted: "#565d78", line: "#d3dae8", line-strong: "#c0c9dd", brand: "#23346b", brand-2: "#17234d",
  brand-soft: "#e1e7f6", accent: "#c8452d", accent-soft: "#fbe4dd", on-brand: "#fcfdff", danger: "#a3223f",
  warning: "#8f5a14", success: "#2f6b47", info: "#1f6a92", insight: "#7b4fa0"
}
colors-dark: {
  bg: "#0f1220", panel: "#161a2e", panel-2: "#1d2240", panel-3: "#272d50", ink: "#eceefa",
  muted: "#a0a5c2", line: "#2a3050", line-strong: "#3b4474", brand: "#a6b6f7", brand-2: "#c6d0fb",
  brand-soft: "#1f2750", accent: "#f08462", accent-soft: "#3a2320", on-brand: "#0c1022", danger: "#f0829a",
  warning: "#e0b063", success: "#8fcca0", info: "#86bcd6", insight: "#c4a6e6"
}
typography:
  body: { family: "IBM Plex Sans Arabic", token: "--font-sans", size: "14px", weight: 400, lineHeight: 1.5 }
  display: { family: "Amiri Display", token: "--font-display", size: "34px / 46px (md)", weight: 700 }
  section-title: { family: "IBM Plex Sans Arabic", size: "18px / 20px (md)", weight: 600, lineHeight: 1.35 }
  body-copy: { family: "IBM Plex Sans Arabic", size: "14px", weight: 400, lineHeight: 1.9 }
  meta: { family: "IBM Plex Sans Arabic", token: "--text-meta", size: "12px", weight: 600, lineHeight: 1.6 }
  button: { family: "IBM Plex Sans Arabic", size: "14px (sm: 12px)", weight: 600 }
  loaded-weights: { "IBM Plex Sans Arabic": [400, 500, 600, 700], "Amiri Display": [700] }
rounded: {
  radius-lg: "8px", radius-xl: "10px", radius-2xl: "13px", radius-3xl: "17px", status-pill: "6px", tone-chip: "999px"
}
spacing: {
  touch-min: "44px", page-inline: "16px / 28px (md) / 36px (lg)", page-block: "24px / 32px (md) / 40px (lg)", card-padding: "20px / 24px (md)",
  content-max: "1440px", sidebar: "276px", rail: "76px", topbar: "68px"
}
# motion = --m-ease / --m-dur-1..3 / --m-step / --m-rise in src/motion.css
motion: {
  ease: "cubic-bezier(0.2, 0.7, 0.2, 1)", dur-1: "120ms", dur-2: "180ms", dur-3: "260ms", step: "40ms", rise: "8px"
}
---

# DESIGN.md — AcademicOS

> نظام التصميم البصري للمنصة، مكتوباً ليقرأه إنسانٌ ووكيلٌ ذكيّ معاً.
> **كل قيمةٍ هنا مقيسةٌ من الشيفرة نفسها** (`src/index.css` و`src/styles/identity.css`
> و`src/motion.css` وما يُحمَّل بعدها في `src/main.tsx`)، لا مقترحةً ولا مؤلَّفة.
> إن اختلف هذا الملف عن الشيفرة فالشيفرة هي الحق، ويُصحَّح هذا الملف — لا العكس.
>
> الصيغة على مواصفة `DESIGN.md` (Google Stitch). ترتيب التحميل الفعلي:
> `index.css` (وفيه `styles/brand.css`) ← `styles/identity.css` ← `dna-theme.css` ← `motion.css`
> ← `final-polish.css` ← `duo.css` ← `beauty.css` ← `duo-edges.css` ← `duo-device.css`
> ← `styles/dock-motion.css` ← `styles/hero-refresh.css` ← `styles/apple-calm.css` ← `design/signature.css`.

## ١) الجوّ البصري والفلسفة

منصةُ عملٍ أكاديمي: من الواجب إلى الدليل. الهوية اسمها في الشيفرة **«دفتر الأدلة»**
(`styles/identity.css`): حبرٌ نيليّ داكن (`--brand`) على ورقٍ أزرق-رمادي فاتح (`--bg`)،
وختمٌ زنجفريّ (`--accent`) هو قلم المراجِع، لا يظهر إلا حيث يوجد دليل أو فعلٌ رئيسي.
فوقها طبقة «Apple calm» (`styles/apple-calm.css`) التي أزالت الورق المسطَّر وأبقت سطحاً هادئاً.

المبادئ الحاكمة:

- **لونان لا ثالث لهما للهوية.** النيلي للبنية والتنقل والأفعال، والزنجفر للختم وزرّ الإضافة وعلامة الـ eyebrow.
- **خطٌّ كتابيّ للعناوين الكبرى، خطٌّ صافٍ لكل ما عداها.** Amiri Display لـ`h1`/`h2`/`.page-title` والأرقام الكبرى فقط.
- **بطاقة فهرسة لا فقاعة.** زوايا 8–17px، حدّ حبريّ رفيع، وحافة علوية 2px بلون العلامة على `.academic-card`.
- **الحالة ختم.** `.status-pill` مستطيل بزاوية 6px وإطار مزدوج، لونه من `data-tone`.
- **الحركة قصيرة ومرة واحدة.** `transform`/`opacity` فقط، ولا حركة إطلاقاً داخل `[data-motion="off"]` (التصحيح والتسليم).
- **ثماني لغات، RTL أصل.** خصائص منطقية، وقواعد خاصة لـ`html[data-locale]` (ar/ur/hi/zh).

> **بطل الصفحة العامة** (`styles/hero-refresh.css`): سطح مسطّح `#f2f4f9` نهاراً و`--bg` ليلاً بلا هالات متدرّجة؛ الزنجفر يبقى لكلمة الـ eyebrow وعلامة الاختيار فقط.

## ٢) لوحة الألوان وأدوارها

المتغيّرات قيم HEX كاملة في `src/index.css`، ومربوطة بـTailwind عبر `@theme`
(`--color-brand: var(--brand)` …) فتعمل `bg-brand`, `text-ink`, `border-line`, `bg-danger/10`.
المشتقّات تُبنى بـ`color-mix()` من الرموز نفسها. **لا تكتب لوناً حرفياً في مكوّن؛ استعمل الرمز.**

### النهار (`:root`)

| الرمز | القيمة | الدور |
|---|---|---|
| `--bg` | `#edf0f6` | أرضية الصفحة (وهي `theme-color` النهاري) |
| `--panel` | `#fcfdff` | سطح البطاقات والحقول والشريط الجانبي |
| `--panel-2` | `#e6eaf3` | سطح ثانٍ: تمرير الأزرار الشبحية، صفوف الجداول |
| `--panel-3` | `#dce2ef` | أرضية الزرّ المعطَّل |
| `--ink` | `#131a33` | النص الأساسي والعناوين |
| `--muted` | `#565d78` | النص الثانوي والوصفي |
| `--line` | `#d3dae8` | الحدّ الفاصل الافتراضي (`.hairline`) |
| `--line-strong` | `#c0c9dd` | حدّ التمرير والتأكيد |
| `--brand` | `#23346b` | النيلي: الزرّ الأساسي، الرابط النشط، حلقة التركيز |
| `--brand-2` | `#17234d` | نيليّ أعمق للنص فوق `brand-soft` |
| `--brand-soft` | `#e1e7f6` | غسلة نيلية: الشارات، الاختيار، الزرّ الثانوي |
| `--accent` | `#c8452d` | الزنجفر: زرّ الإضافة في الشريط السفلي، علامة eyebrow، حافة الرابط النشط |
| `--accent-soft` | `#fbe4dd` | غسلة زنجفرية للتحذير الهادئ |
| `--accent-ink` | `color-mix(in srgb, var(--accent) 72%, black)` | زنجفر للنص الصغير (≥4.5:1) |
| `--on-brand` | `#fcfdff` | النص فوق أي سطح مملوء بـ`--brand` |
| `--danger` | `#a3223f` | حالة: خطأ / محجوب |
| `--warning` | `#8f5a14` | حالة: تحذير / يحتاج مراجعة |
| `--success` | `#2f6b47` | حالة: نجاح / مكتمل |
| `--info` | `#1f6a92` | حالة: معلومة / قيد التنفيذ |
| `--insight` | `#7b4fa0` | حالة: استبصار (مخرجات التحليل) |
| `--ring` | `color-mix(in srgb, var(--brand) 28%, transparent)` | هالة تركيز الحقل |

### الليل (`:root.dark`)

| الرمز | القيمة | الدور |
|---|---|---|
| `--bg` | `#0f1220` | أرضية ليلية نيلية لا سوداء (وهي `theme-color` الليلي) |
| `--panel` | `#161a2e` | سطح البطاقات |
| `--panel-2` | `#1d2240` | سطح ثانٍ |
| `--panel-3` | `#272d50` | أرضية الزرّ المعطَّل |
| `--ink` | `#eceefa` | نص أساسي فاتح مائل للأزرق |
| `--muted` | `#a0a5c2` | نص ثانوي |
| `--line` | `#2a3050` | الحدّ الفاصل |
| `--line-strong` | `#3b4474` | حدّ التأكيد |
| `--brand` | `#a6b6f7` | النيلي **يفتح** ليلاً (لذلك وُجد `--on-brand`) |
| `--brand-2` | `#c6d0fb` | أفتح من الأساس |
| `--brand-soft` | `#1f2750` | غسلة نيلية داكنة |
| `--accent` | `#f08462` | زنجفر مسائي أفتح |
| `--accent-soft` | `#3a2320` | غسلة زنجفرية داكنة |
| `--accent-ink` | `var(--accent)` | لا تعتيم ليلاً |
| `--on-brand` | `#0c1022` | نص داكن فوق النيلي الفاتح |
| `--danger` | `#f0829a` | خطأ |
| `--warning` | `#e0b063` | تحذير |
| `--success` | `#8fcca0` | نجاح |
| `--info` | `#86bcd6` | معلومة |
| `--insight` | `#c4a6e6` | استبصار |
| `--ring` | `color-mix(in srgb, var(--brand) 38%, transparent)` | هالة التركيز |

**ألوان الحالة عبر `data-tone` لا عبر أصناف لونية:** `brand · accent · danger · warning · success · info · insight · muted`
(`styles/brand.css:708-715`) تضبط `--tone`، ومنه يشتقّ `.tone-chip` نصّه وخلفيته وحدّه.
`src/components/StatusPill.tsx` يربط كل حالة بنبرتها. تباين عالٍ: `.a11y-high-contrast` يغمّق `--muted`/`--line`.

### ألوان المزوّدين («حسابٌ واحد»)

زرّا «الدخول بحساب أبل» و«الدخول بحساب قوقل» (`src/components/LinkedSignIn.tsx`، صنف `.idp-button`) بألوانٍ
تفرضها إرشادات أبل وقوقل، لا من هوية المنصة، ولا تُستعمل لغيرهما. معرّفة في `src/index.css`:

| الرمز | النهار | الليل |
|---|---|---|
| `--idp-apple-bg` / `--idp-apple-fg` | `#000000` / `#ffffff` | `#ffffff` / `#000000` |
| `--idp-google-bg` / `--idp-google-fg` | `#ffffff` / `#1f1f1f` | `#131314` / `#e3e3e3` |
| `--idp-google-line` | `#747775` | `#8e918f` |
| `--idp-g-blue/green/yellow/red` (حرف G) | `#4285f4` / `#34a853` / `#fbbc05` / `#ea4335` | كالنهار |

الزرّان بالحجم نفسه (44px، زاوية `--radius-xl`)، أبل أولاً، والنص عبر `t()`.

## ٣) قواعد الطباعة

| الاستعمال | العائلة | الرمز / الصنف | المقاس | الوزن |
|---|---|---|---|---|
| العناوين الكبرى `h1`/`h2`/`.page-title` والأرقام الكبرى | `"Amiri Display", "IBM Plex Sans Arabic", "Noto Naskh Arabic", serif` | `--font-display` | 34px ← 46px (`md`)، 32px تحت 640px، 34px داخل `.role-home` | 700 |
| عنوان القسم / البطاقة | `"IBM Plex Sans Arabic", …` | `.section-title` | 18px ← 20px (`md`) | 600 |
| المتن الوصفي | IBM Plex Sans Arabic | `.body-copy` | 14px، سطر 1.9 (1.8 للعربية) | 400 |
| الواجهة والأزرار | IBM Plex Sans Arabic | `--font-sans` / `text-sm` | 14px (زرّ `sm`: 12px) | 600 للأزرار |
| البيانات الوصفية والشارات | IBM Plex Sans Arabic | `--text-meta` / `.text-meta` / `.eyebrow` | 12px | 600–700 |

- الخطّان **مستضافان ذاتياً** (`/fonts/*.woff2`): Plex بالأوزان 400/500/600/700، وAmiri بـ700 وحده. لا تطلب وزناً غيرها.
- Amiri للعربية واللاتينية فقط؛ `ur`/`hi`/`zh` تبقى على خطوطها (`identity.css:69`). الأردية `Noto Nastaliq Urdu`.
- **أرضية 12px قاطعة:** `text-[9px]`…`text-[11.5px]` تُرفع قسراً إلى 12px (`index.css:1223`). لا تكتب أصغر منها.
- الحقول على ≤1023px بمقاس 16px (iOS يكبّر الصفحة تحت ذلك).
- ارتفاع سطر العناوين العربية 1.42 (`identity.css:80`)، وتباعد الحروف `0`/`normal` لكل خط متّصل.
- الأرقام الجدولية: `.mono-number` و`tabular-nums lining-nums` على كل عدّاد ودرجة.
- محرّر الكتابة `.writer-canvas` وحده بوجهٍ مَصليّ (`"Noto Serif", Georgia…`)، وللعربية Plex ثم Naskh.

## ٤) تنسيق المكوّنات

**الزرّ (`src/components/ui/button.tsx`، صنف `.ui-button`):** ارتفاع 44px (`lg`: 48px)، زاوية 10px، وزن 600.
- `default`: خلفية `--brand` مسطّحة، نص `--on-brand`، ظلّ `inset 0 -2px 0` أسود 28% + `0 6px 14px` نيلي 20% (ختم مطبوع). التمرير يمزج 10% زنجفر.
- `outline`: خلفية `--panel`، حدّ `ink 18% + line`. `ghost`: شفاف يكتسب `--panel-2`. `secondary`: `--brand-soft`/`--brand-2`. `danger`: `--danger` ونص أبيض.
- المعطَّل: `--panel-3` مسطّح بنص مقروء، لا تعتيم (`final-polish.css:33`).

**البطاقة (`ui/card.tsx`: `academic-card panel-flat`):** خلفية `panel 97%`، حدّ `ink 11% + line`، زاوية `--radius-2xl` 13px،
حافة علوية `2px` بـ`brand 62%`، ظلّ `--shadow-xs`. الحشوة `p-5 md:p-6`. `.panel` للأسطح الأعلى بـ`--shadow-sm`.

**الحقل (`.field`):** ارتفاع ≥44px، زاوية 10px، خلفية `--panel`، حدّ `ink 14% + line`؛ التركيز: حدّ `--brand` + `0 0 0 3px var(--ring)`.
`select` داخل `.app-main` والحوارات: زاوية 12px بمظهر التطبيق (`apple-calm.css`، القسم ٤).
**حقل التاريخ (`ui/DateField.tsx` + `.date-field`):** لا يظهر حقل تاريخٍ أصليّ؛ القيمة تُكتب بلغة المستخدم، والحقل الأصليّ شفّاف فوقها (يبقى منتقي النظام ولوحة المفاتيح). ارتفاع ≥48px، زاوية 12px.
**الشارة التجريبية على الهاتف (`.demo-chip`):** «بيئة تجريبية» + خروج، في الشريط العلويّ تحت 640px.

**الشارة:** `.status-pill.tone-chip` — 12px/700، زاوية 6px، إطار مزدوج داخلي بلون النبرة. `.tone-chip` وحدها كبسولة 999px.

**الترويسة (`.app-topbar` في `src/components/Layout.tsx:604`):** `sticky top-0`، ارتفاع 68px (≥64px تحت 1024px مع المنطقة الآمنة)،
زجاج: `color-mix(--bg 90%, transparent)` + `backdrop-blur-xl`، حدّ سفلي `--line`. تحمل زرّ القائمة والبحث (`.command-trigger`) واللغة و`ThemeSwitcher`.

**الشريط الجانبي (`.app-sidebar--desktop`، ≥1024px):** عرض 276px، خلفية `panel 96% + brand-soft`، خطّ هامش زنجفري 1px على حافته.
الرابط النشط: خلفية `--brand`، نص `--on-brand`، حافة `inset 4px` زنجفرية. بين 600 و1023px يصير عموداً أيقونياً 76px (`duo.css`).

**الشريط السفلي (`nav.mobile-dock`، `Layout.tsx:838`، تحت 600px):** عائم، 5 خانات، إزاحة 8px من الجانبين و`max(10px, safe-area)` من الأسفل،
زاوية 20px، خلفية `--panel`، حدّ 1px. الوجهة النشطة يرسمها مؤشّر منزلق `.dm-ind` بلون `--brand` (`styles/dock-motion.css` + `src/lib/dockMotion.ts`).
زرّ الوسط `.mobile-add-button`: 42×42px، زاوية 14px، خلفية `--accent`. يختفي عند فتح حوار أو لوحة المفاتيح، وداخل تطبيق Apple (`html[data-native-shell]`) يحلّ محلّه شريط أصلي.

**منتقي المظهر (`src/components/ThemeSwitcher.tsx`):** قائمة `select` بثلاثة خيارات: `system` تلقائي (الافتراضي) / `light` نهاري / `dark` ليلي،
تُحفظ في `localStorage["academicos-theme"]` (`src/contexts/AppContext.tsx`). في الترويسة، وفي الدرج الجانبي تحت 640px، وفي `PublicHeader.tsx` والإعدادات.

**الحوار ولوحة الأوامر:** `.command-palette` بـ`--shadow-lg` وزاوية `rounded-2xl`؛ الخلفية `bg-black/25 backdrop-blur-sm`. منشئ الواجب ورقة كاملة على الهاتف بزاوية علوية 18px.

## ٥) مبادئ التخطيط

- **عرض المحتوى:** `max-w-[1440px]` ثم `mx-auto` داخل `.app-main`؛ الصفحات العامة `.public-bar` بـ`72rem`.
- **الحواف:** `px-4 py-6` ← `md:px-7 md:py-8` ← `lg:px-9 lg:py-10`.
- **سلّم نصف القطر** (`identity.css:38-41`، يعلو قيم Tailwind الافتراضية): `rounded-lg` 8px · `rounded-xl` 10px · `rounded-2xl` 13px · `rounded-3xl` 17px.
- **القشرة:** شريط جانبي 276px (≥1024) · عمود أيقوني 76px (600–1023) · شريط سفلي (<600). المحتوى يُزاح بـ`margin-inline-start`.
- عناصر `flex`/`grid` تأخذ `min-width: 0` افتراضاً؛ النصوص الطويلة تلتفّ ولا تدفع البطاقة.
- الأيقونات Lucide بسماكة 1.8 موحّدة (`svg.lucide`).

## ٦) العمق والارتفاع

| الرمز | النهار | الليل | الاستعمال |
|---|---|---|---|
| `--shadow-xs` | `0 1px 2px rgba(20, 24, 43, 0.045)` | `0 1px 2px rgba(0, 0, 0, 0.18)` | البطاقة المسطّحة، الزرّ، الحقل |
| `--shadow-sm` | `0 8px 24px rgba(20, 24, 43, 0.055), 0 1px 2px rgba(20, 24, 43, 0.04)` | `0 10px 28px rgba(0, 0, 0, 0.18), 0 1px 2px rgba(0, 0, 0, 0.14)` | `.panel`، تمرير البطاقة الرابط |
| `--shadow` | `0 18px 48px rgba(20, 24, 43, 0.075), 0 2px 8px rgba(20, 24, 43, 0.035)` | `0 22px 58px rgba(0, 0, 0, 0.26), 0 3px 9px rgba(0, 0, 0, 0.18)` | بطاقات الرحلة عند التمرير |
| `--shadow-lg` | `0 30px 80px rgba(20, 24, 43, 0.13), 0 8px 24px rgba(20, 24, 43, 0.055)` | `0 34px 90px rgba(0, 0, 0, 0.38), 0 10px 30px rgba(0, 0, 0, 0.22)` | لوحة الأوامر، بطاقة الدخول |

**سلّم الارتفاع:** `--bg` → `--panel` + حدّ → `--shadow-xs` → `--shadow-sm` → `--shadow-lg` للطبقات العائمة وحدها.
تحت 640px تنزل `.panel` إلى `--shadow-xs`. **الزجاج** لطبقة التنقل فقط: `.app-topbar` (blur-xl) والشريط السفلي؛ لا `backdrop-filter` على بطاقة محتوى في عملٍ جديد.

**الحركة** (`src/motion.css`): `--m-ease: cubic-bezier(0.2, 0.7, 0.2, 1)` · `--m-dur-1` 120ms · `--m-dur-2` 180ms · `--m-dur-3` 260ms · تدرّج `--m-step` 40ms (8 عناصر حدّاً أقصى) · صعود `--m-rise` 8px.

## ٧) افعل ولا تفعل

**افعل**

- استعمل الأصناف الدلالية: `bg-panel`, `text-ink`, `text-muted-foreground`, `border-line`, `.hairline`, `.brand-bg`, `.brand-soft-bg`.
- عبّر عن الحالة بـ`data-tone` و`<StatusPill>`، وعن النص فوق العلامة بـ`--on-brand` (النيلي يفتح ليلاً).
- ابنِ من `<Button>` و`<Card>` و`.field` و`.eyebrow`/`.section-title`/`.page-title`/`.body-copy`.
- حرّك برموز `--m-*` وحدها، داخل `prefers-reduced-motion: no-preference` وخارج `.a11y-reduced-motion`.
- ضع `data-motion="off"` على شاشات التصحيح وإدخال الدرجات والتسليم.

**لا تفعل**

- ❌ لا لون حرفي في مكوّن (`#23346b`, `text-amber-500`, `text-white` فوق `--brand`).
- ❌ لا ورق مسطَّر ولا شبكة خلف المحتوى — `apple-calm.css` أزالها بـ`!important`؛ لا تُعِدها.
- ❌ لا نص تحت 12px، ولا وزن 800/900 (غير محمّل؛ يُزيَّف).
- ❌ لا `left`/`right`/`ml-`/`mr-` — خصائص منطقية فقط؛ `scripts/global-ui-audit.cjs` يفحصها.
- ❌ لا نصّ حرفيّ في JSX؛ كل نص عبر `t()` بثماني لغات.
- ❌ لا ملف CSS جديد يُحمَّل «أخيراً» ولا `!important` جديد لحسم تعارض؛ عدّل القاعدة في مصدرها.
- ❌ لا تدرّجات جديدة على الأزرار والبطاقات؛ التدرّجات القائمة (غسلة أعلى الصفحة، `.brand-hero`, `.journey-card--*`) تبقى كما هي.
- ❌ **لا تغيّر جمالياتٍ قائمة ولا الشعار/الختم بلا طلبٍ صريح من المالك.**

## ٨) السلوك التجاوبيّ

- نقاط الانكسار العاملة: **600px** (شريط سفلي ↔ عمود أيقوني)، **640px** (`sm`)، **768px** (`md`)، **1024px** (`lg`: الشريط الجانبي الكامل)، و`1536px` لشريحة التنبؤ.
- تحت 1024px: كل هدف لمس ≥44px قسراً، `.truncate` يلتفّ بدل القطع، والجداول تُمرَّر داخل نفسها أو تصير بطاقات (`table.mobile-cards` تحت 1280px).
- تحت 640px: منتقي المظهر وزرّ الخروج ينتقلان من الترويسة إلى الدرج؛ أزرار ترويسة الصفحة بعرض كامل.
- `.app-main` تترك `7.7rem + safe-area` أسفلها تحت 1024px كي لا يغطّي الشريط السفلي المحتوى.
- المناطق الآمنة عبر `--sa-t/--sa-b/--sa-start/--sa-end` (`duo-edges.css`)؛ iPhone Duo له طبقاته: `duo.css`, `duo-edges.css`, `duo-device.css` (`html[data-device="duo"]`).
- `.app-shell` بـ`overflow-x: clip`؛ **جسم الصفحة لا يُمرَّر أفقياً أبداً**. الحدّ الأدنى للعرض 320px.
- `prefers-reduced-motion` و`.a11y-reduced-motion` يوقفان الحركة؛ `.a11y-large-text` يكبّر الخط 112.5%.

### iPhone Duo

- داخل تطبيق iOS لا رأس ولا شريط من الصفحة (`signature.css`)؛ التنقل كله أصلي.
- «المقررات» في الكتاب المفتوح: القائمة في صفحة وتكليفات المقرر المختار (`.course-pane`) في الصفحة المقابلة، بتلاشٍ ٢٠٠ مللي.
- «وضع الوقفة» (`.viva-stand`) في تمرين المناقشة فقط: السؤال فوق الطيّة بمقاس `clamp(1.5rem,5vw,2.25rem)`، وأزرار لمس بارتفاع ٥٦ تحتها.

---

## ٩) دليل الوكيل الذكيّ

انسخ الكتلة التالية إلى أيّ وكيلٍ يولّد واجهةً لهذه المنصة:

```
الهوية: AcademicOS — منصة أكاديمية RTL متعددة اللغات، «دفتر الأدلة»: حبر نيلي وختم زنجفري.
React 19 + Tailwind v4 · الرموز في src/index.css · الليل بصنف .dark على html
النهار: أرضية #edf0f6 · سطح #fcfdff · حبر #131a33 · ثانوي #565d78 · حدّ #d3dae8
       نيلي #23346b (غسلته #e1e7f6) · زنجفر #c8452d (غسلته #fbe4dd) · نص فوق النيلي #fcfdff
الليل: أرضية #0f1220 · سطح #161a2e · حبر #eceefa · ثانوي #a0a5c2 · حدّ #2a3050
       نيلي #a6b6f7 · زنجفر #f08462 · نص فوق النيلي #0c1022
الحالات (data-tone): danger #a3223f · warning #8f5a14 · success #2f6b47 · info #1f6a92 · insight #7b4fa0
العناوين الكبرى "Amiri Display" 700 · كل ما عداها "IBM Plex Sans Arabic" 400/500/600/700
المقاسات 12 / 14 / 18 / 20 / 34 / 46px · أصغر نص 12px · الحقول 16px على الهاتف
نصف القطر 8 / 10 / 13 / 17px · الشارة 6px · المحتوى 1440px · الشريط الجانبي 276px · الترويسة 68px
الحركة cubic-bezier(0.2, 0.7, 0.2, 1) بمدد 120 / 180 / 260ms · لا حركة داخل data-motion="off"
التنقل: ترويسة زجاجية لاصقة + شريط جانبي (≥1024) / عمود 76px (600–1023) / شريط سفلي عائم (<600)
المظهر: تلقائي / نهاري / ليلي (ThemeSwitcher) · لا ورق مسطّر · لا نص حرفي في JSX · خصائص منطقية
```

**أسئلة يجب أن يجيب عنها الوكيل بنعم قبل التسليم:**

1. هل تعمل الشاشة في الليل والنهار بلا لونٍ محفور، والنص فوق `--brand` يستعمل `--on-brand`؟
2. هل كل حالةٍ معبَّرٌ عنها بـ`data-tone` لا بصنفٍ لونيّ من لوحة Tailwind؟
3. هل جسم الصفحة خالٍ من التمرير الأفقي على 375px و320px، وكل هدف لمس ≥44px؟
4. هل لا يوجد نص تحت 12px ولا وزن خارج 400/500/600/700؟
5. هل كل نصّ يمرّ عبر `t()` وكل إزاحة بخاصية منطقية؟
6. هل فُحصت الشاشة داخل WebView وعلى iPhone Duo كما يطلب `AGENTS.md`؟
7. هل بقيت الجماليات القائمة والشعار كما هي؟

## ١٠) قواعد العائلة (مشتركة بين كل تطبيقات المالك)

هذا القسم واحد حرفياً في كل مستودع. يتغيّر بين التطبيقات اللون والخط والتوقيع البصري فقط؛ هذه القواعد لا تتغيّر.

**الطبقات**

- طبقة واحدة: لا بطاقة داخل بطاقة، ولا خلفيات مسطّرة أو شبكية خلف المحتوى.
- فعل رئيسي واحد في كل شاشة بلون التطبيق؛ بقية الأفعال محايدة.
- لا عناصر عائمة فوق المحتوى. ما يحتاج أن يبقى ظاهراً مكانه شريط التنقل أو الترويسة.
- المحتوى يبدأ في النصف الأعلى من الشاشة الأولى على الجوال؛ الترويسة سطر واحد.

**الزجاج**

- الزجاج لطبقة التنقل وحدها: الشريط السفلي، الترويسة، الورقة السفلية، القوائم. لا زجاج على بطاقات المحتوى ولا فوق نص يُقرأ.
- وصفة واحدة: حيث تُستعمل مكتبة `glisse` فهي المصدر (متغيّراتها `--lg-*`)، وحيث لا تُستعمل يُعاد استعمال وصفة شريط التنقل القائمة. لا وصفات `backdrop-filter` جديدة مكتوبة باليد.
- يصير معتماً مع `prefers-reduced-transparency` و`prefers-contrast: more`.
- مع `glisse` على Android يُطفأ الانكسار (`data-glisse-refraction="off"`) ويبقى الغباش واللون.
- مع `glisse` في صفحة عربية: الشريط يُرسم `dir="ltr"` وتُعكس عناصره، لأن الإصدار 1.0.2 يضع عدسة التحديد من اليسار دائماً.

**المظهر**

- الافتراضي يتبع الجهاز، ومعه منتقٍ بثلاثة خيارات: تلقائي / نهاري / ليلي.
- الوضعان مواطنان متساويان: كل شاشة تُفحص فيهما قبل التسليم.
- لا لون حرفي في مكوّن. كل لون يأتي من رمز دلالي.
- ألوان الحالات بأدوار ثابتة: نجاح، تحذير، معلومة، خطأ، محايد. اللون للحالة لا للزينة.

**الطباعة**

- سلّم خط من ست إلى سبع درجات. لا مقاسات عشوائية خارج السلّم.
- أصغر نص 12px، والنص الثانوي يحقق تباين AA.
- لا تغليظ مزيّف: لا يُطلب وزن غير محمّل فعلاً.

**الحركة**

- ثلاث مدد: 120ms و180ms و260ms، ومنحنى واحد `cubic-bezier(.2,.7,.2,1)`.
- `prefers-reduced-motion` يوقف الانتقالات والحركات معاً.

**اللمس والتجاوب**

- أهداف اللمس 44px فأكثر.
- المناطق الآمنة محترمة في الأعلى والأسفل، ولا تمرير أفقي لجسم الصفحة على 375px.
- RTL أصل: خصائص منطقية (`inset-inline`, `margin-inline`) لا `left`/`right`.
- عربية كاملة: لا عناصر متصفح خام بالإنجليزية (منتقي تاريخ، قوائم، رسائل تحقق).

**الحالات**

- لكل شاشة حالة فراغ وخطأ وتحميل مرسومة: أيقونة وجملة وزر واحد.

**حدود ثابتة**

- الشعار والأيقونة والـ favicon وعلامة شاشة الإطلاق مجمّدة. لا تُغيَّر.
- كل تغيير في الموقع يُستكمل في Apple وGoogle وعلى iPhone Duo (انظر `AGENTS.md`).
- لا تغيّر جماليات قائمة بلا طلب صريح من المالك.
- إن اختلف هذا الملف عن الشيفرة فالشيفرة هي الحق، ويُصحَّح الملف.

## ١١) انجراف معروف

تعارضات مثبتة في الشيفرة. «المعتمد» هو ما يفوز فعلاً في التتالي أو ما وُثّق مقصوداً. الاستنتاجات كلها
**بحسب ترتيب التحميل، غير مفحوص في المتصفح** ما لم يُذكر غير ذلك.

| الموضوع | القيمة أ | القيمة ب | المعتمد |
|---|---|---|---|
| رموز الحركة | `--ease-out-quint` `cubic-bezier(0.22, 1, 0.36, 1)` و`--dur-fast/base/slow` 180/320/620ms — `src/styles/brand.css:35-39` | `--m-ease` `cubic-bezier(0.2, 0.7, 0.2, 1)` و`--m-dur-1/2/3` 120/180/260ms — `src/motion.css:11-14` | **ب** (يطابق قواعد العائلة). المجموعتان حيّتان معاً؛ رموز `brand.css` تُرحَّل تدريجياً. |
| منحنيات خارج الرموز | `cubic-bezier(.32,.72,0,1)` و`cubic-bezier(.34,1.56,.64,1)` — `src/styles/dock-motion.css:12,23` | `--m-ease` — `src/motion.css:11` | **ب** للعمل الجديد؛ منحنيا الشريط قائمان. |
| خلفية الشريط السفلي | `background: var(--panel) !important` معتم — `src/index.css:341` | `color-mix(in srgb, var(--panel) 78%, transparent)` + `saturate(180%) blur(20px)` — `src/styles/apple-calm.css:27-29` | **أ** يفوز (`!important`)، فالغباش يُحسب ولا يُرى. المقصود الموثّق هو **ب** (شريط زجاجي). |
| تموضع الشريط السفلي | `fixed inset-x-0 bottom-0 border-t px-2 pt-2` — `src/components/Layout.tsx:838` | `inset-inline: 10px !important; bottom: max(10px, …); padding: 7px 8px 6px !important` — `src/index.css:335-340`، ثم `padding-top: 4px !important` — `apple-calm.css:26` | **ب**: عائم بحشوة `4px 8px 6px`. أصناف Tailwind في JSX ميتة. |
| زاوية الشريط السفلي | 22px — `src/index.css:339` | 1rem — `src/styles/identity.css:160`؛ 20px — `src/duo.css:69` | **20px** تحت 600px (محدِّد أعلى). |
| ظلّ الشريط السفلي | `0 14px 40px rgba(20, 24, 43, .16)…` — `src/index.css:342`؛ `inset 0 0 0 1px var(--line), 0 10px 30px…` — `src/beauty.css:277` | `0 -0.5px 0 var(--line)` — `src/styles/apple-calm.css:30` | **ب** على الهواتف غير Duo. |
| زاوية البطاقة | 20px — `src/index.css:222`؛ 18px تحت 640px — `src/index.css:422`؛ `rounded-2xl` — `src/components/ui/card.tsx:5` | `var(--radius-2xl)` = 13px — `src/styles/identity.css:96` | **13px**. |
| سلّم نصف القطر | قيم Tailwind الافتراضية لـ`rounded-lg…3xl` | `--radius-lg/xl/2xl/3xl` = 0.5/0.625/0.8125/1.0625rem — `src/styles/identity.css:38-41` | **ب** (`:root` خارج الطبقات يعلو `@layer theme`). |
| زاوية زرّ الأيقونة | 13px — `src/index.css:219` | 0.625rem — `src/styles/identity.css:115` | **10px**. |
| الزرّ الأساسي | تدرّج `linear-gradient(145deg, …)` — `src/index.css:214` | `background: var(--brand)` مسطّح — `src/styles/identity.css:102` | **ب**. |
| خلفية الصفحة | هالتان `radial-gradient` — `src/index.css:94-97`؛ ورق مسطَّر `repeating-linear-gradient` — `src/styles/identity.css:52-58` و`src/beauty.css:8` | غسلة علوية واحدة، بلا تسطير — `src/styles/apple-calm.css:10-17` | **ب** (`!important`). ترويسة `identity.css` ما زالت تصف الورق المسطَّر. |
| أصغر نص | 12px ثم 10.5px ثم 11.5px ثم 9.5px لـ`text-[11px]` — `src/index.css:403,425,426,467` | `12px !important` — `src/index.css:1223` | **12px**. القواعد الأربع ميتة؛ و`text-[11px]` مكتوبة 56 مرة في `.tsx`. |
| أوزان غير محمّلة | `font-weight: 800` — `src/index.css:589`؛ `900` — `src/index.css:623` | المحمّل 400/500/600/700 — `src/styles/brand.css:8-15` | **700 حدّاً أقصى**؛ 800/900 تُزيَّف. |
| بقايا الهوية الخضراء | `:root.dark .strip-deep { linear-gradient(120deg, #12362c, #0b241d 72%) }` — `src/styles/brand.css:811-812` | `.strip-deep { linear-gradient(120deg, #23346b, #101a3d 72%) }` — `src/styles/brand.css:808-809` | **النيلي**؛ الأخضر الليلي أثر من الهوية السابقة. |
| لون حرفي في حالة | `.demo-pill` بـ`#92400e`/`#8a4b06`/`#d97706`/`#fbbf24` — `src/index.css:585`, `src/beauty.css:14-16` | `--warning` `#8f5a14` — `src/index.css:40` | **الرمز**. الاستثناء قائم ولا يُقلَّد. |

# تحديث السطح البصري — 2026-12-16

تستخدم طبقة `styles/apple-calm.css` رموز الهوية النيلية الحالية لزجاج التنقل، وحدّاً مستمداً من العلامة وظلّاً متعدد الطبقات. الشريط الجانبي العادي منفصل عن الحواف، وتبقى قواعد Duo والقشرة الأصلية مستقلة. كبسولة الهاتف تحافظ على جميع الوجهات وتعرض تسمية الوجهة الحالية، مع مساحة آمنة وإخفاء عند تقلص مساحة لوحة المفاتيح. تتبع العدسة الوجهة القائمة بحركة العرض الموجودة في `lib/dockMotion.ts`.

تبقى بطاقات المحتوى معتمة بحد موحد. خط الواجهة IBM Plex Sans Arabic للعناوين والأرقام؛ يقتصر الخط الزخرفي على سطر الترحيب أو البطل. تتوقف الحركة عند طلب تقليلها ويصبح الزجاج معتماً عند تقليل الشفافية.
