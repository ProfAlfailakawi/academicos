import { Component, type ErrorInfo, type ReactNode } from "react";

/**
 * آخر شبكة أمان للواجهة: خطأ عرضٍ واحد كان يُسقط الشجرة كلها إلى صفحة بيضاء
 * بلا مخرج. هنا يرى المستخدم رسالة وزر إعادة تحميل بدل ذلك.
 */
export class ErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false };

  static getDerivedStateFromError() {
    return { failed: true };
  }

  componentDidCatch(error: Error, info: ErrorInfo) {
    console.error("Unhandled render error", error, info.componentStack);
  }

  render() {
    if (!this.state.failed) return this.props.children;
    const ar = document.documentElement.dir === "rtl";
    return (
      <div role="alert" dir={ar ? "rtl" : "ltr"} className="error-screen" style={{ display: "grid", placeItems: "center", fontFamily: "inherit", textAlign: "center" }}>
        <div style={{ maxWidth: 420 }}>
          <svg className="error-scene" width="120" height="88" viewBox="0 0 132 96" fill="none" aria-hidden="true">
            <ellipse cx="66" cy="86" rx="44" ry="5" fill="currentColor" opacity="0.08" />
            <rect x="38" y="14" width="56" height="64" rx="9" fill="currentColor" opacity="0.06" stroke="currentColor" strokeOpacity="0.3" strokeWidth="2" />
            <path d="M50 32h32M50 42h22" stroke="currentColor" strokeOpacity="0.3" strokeWidth="2.5" strokeLinecap="round" />
            <circle cx="90" cy="64" r="15" fill="var(--brand, #7c2d12)" />
            <path d="M90 56v9M90 70v.5" stroke="#fff" strokeWidth="3" strokeLinecap="round" />
          </svg>
          <h1 style={{ fontSize: 22, fontWeight: 600, marginBottom: 12 }}>
            {ar ? "حدث خطأ غير متوقع" : "Something went wrong"}
          </h1>
          <p style={{ marginBottom: 20, opacity: 0.8 }}>
            {ar ? "لم يُفقد عملك المحفوظ. أعد تحميل الصفحة للمتابعة." : "Your saved work is safe. Reload the page to continue."}
          </p>
          <button type="button" onClick={() => window.location.reload()} style={{ padding: "10px 20px", borderRadius: 10, border: "1px solid currentColor", cursor: "pointer" }}>
            {ar ? "إعادة التحميل" : "Reload"}
          </button>
        </div>
      </div>
    );
  }
}
