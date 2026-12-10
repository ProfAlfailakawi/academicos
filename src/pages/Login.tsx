import React, { useEffect, useRef, useState } from "react";
import {
  Link,
  Navigate,
  useLocation } from "react-router";
import {
  ArrowLeft,
  CheckCircle2,
  FlaskConical,
  KeyRound,
  LockKeyhole,
  ShieldCheck,
} from "lucide-react";
import {
  getMultiFactorResolver,
  PhoneAuthProvider,
  PhoneMultiFactorGenerator,
  RecaptchaVerifier,
  TotpMultiFactorGenerator,
  type MultiFactorInfo,
  type MultiFactorResolver,
} from "firebase/auth";
import { useAuth } from "../contexts/AuthContext";
import { firebaseAuth } from "../lib/firebase";
import { api } from "../lib/api";
import { useI18n } from "../lib/i18n";
import { Button } from "../components/ui/button";
import { Logo } from "../components/brand/Logo";
import { Card, CardContent } from "../components/ui/card";
import { LanguageSwitcher } from "../components/LanguageSwitcher";
import { ThemeSwitcher } from "../components/ThemeSwitcher";
import { InlineLoader } from "../components/ui/AcademicLoader";
import { LinkedSignInButtons } from "../components/LinkedSignIn";

function factorLabel(factor: MultiFactorInfo, t: (key: string) => string) {
  if (factor.factorId === TotpMultiFactorGenerator.FACTOR_ID)
    return factor.displayName || t("login.mfaTotp");
  if (factor.factorId === PhoneMultiFactorGenerator.FACTOR_ID) {
    const phone = (factor as MultiFactorInfo & { phoneNumber?: string }).phoneNumber;
    return factor.displayName || phone || t("login.mfaPhone");
  }
  return factor.displayName || factor.factorId;
}

export function Login() {
  const { t } = useI18n();
  const { user, login, signup, resetPassword, configured, demoAvailable, startDemo } = useAuth();
  const [demoBusy, setDemoBusy] = useState(false);
  const [mode, setMode] = useState<"login" | "signup" | "forgot">("login");
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [accountType, setAccountType] = useState<"student" | "teacher">("student");
  const [institution, setInstitution] = useState("");
  const [teacherNote, setTeacherNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [successMsg, setSuccessMsg] = useState("");
  const [mfaResolver, setMfaResolver] = useState<MultiFactorResolver | null>(null);
  const [mfaFactorIndex, setMfaFactorIndex] = useState(0);
  const [mfaCode, setMfaCode] = useState("");
  const [phoneVerificationId, setPhoneVerificationId] = useState("");
  const recaptchaRef = useRef<RecaptchaVerifier | null>(null);
  const location = useLocation();

  useEffect(() => {
    if (new URLSearchParams(location.search).get("mfa") === "enrolled") {
      setSuccessMsg(t("login.mfaEnrolledSuccess"));
    }
  }, [location.search, t]);

  useEffect(
    () => () => {
      recaptchaRef.current?.clear();
      recaptchaRef.current = null;
    },
    [],
  );

  if (user)
    return <Navigate to={(location.state as any)?.from || "/app"} replace />;

  function resetMfaChallenge() {
    recaptchaRef.current?.clear();
    recaptchaRef.current = null;
    setMfaResolver(null);
    setMfaFactorIndex(0);
    setMfaCode("");
    setPhoneVerificationId("");
    setError("");
    setBusy(false);
  }

  function startMfaChallenge(authError: any) {
    if (!firebaseAuth) throw authError;
    const resolver = getMultiFactorResolver(firebaseAuth, authError);
    if (!resolver.hints.length) throw authError;
    setMfaResolver(resolver);
    setMfaFactorIndex(0);
    setMfaCode("");
    setPhoneVerificationId("");
    setError("");
    setBusy(false);
  }

  function mapAuthError(e: any) {
    if (
      e?.code === "auth/invalid-verification-code" ||
      e?.code === "auth/code-expired"
    )
      return t("login.mfaInvalidCode");
    if (e?.code === "auth/too-many-requests") return t("login.mfaTooManyRequests");
    if (e?.code === "auth/operation-not-allowed") return t("login.firebaseEmailDisabled");
    if (
      e?.code === "auth/invalid-credential" ||
      e?.code === "auth/wrong-password" ||
      e?.code === "auth/user-not-found"
    )
      return t("login.invalidCredentials");
    if (e?.code === "auth/email-already-in-use") return t("login.emailInUse");
    if (e?.code === "auth/weak-password") return t("login.weakPassword");
    return e?.message || t("login.errorGeneric");
  }

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError("");
    setSuccessMsg("");
    try {
      if (mode === "signup") {
        await signup(name, email, password);
        // The account is a normal student account from the first second. A teacher
        // request is only a pending record; the server grants the role after approval.
        if (accountType === "teacher") {
          try {
            await api.submitTeacherRequest({ institution, note: teacherNote || undefined, displayName: name });
          } catch (requestError) {
            console.error("Teacher request could not be sent", requestError);
            try { window.sessionStorage.setItem("academicos.teacherRequestFailed", "1"); } catch { /* storage unavailable */ }
          }
        }
      } else if (mode === "forgot") {
        await resetPassword(email);
        setSuccessMsg(t("login.resetSent"));
        setBusy(false);
      } else {
        await login(email, password);
      }
    } catch (e: any) {
      if (e?.code === "auth/multi-factor-auth-required") {
        try {
          startMfaChallenge(e);
          return;
        } catch (resolverError: any) {
          setError(mapAuthError(resolverError));
          setBusy(false);
          return;
        }
      }
      setError(mapAuthError(e));
      setBusy(false);
    }
  }

  async function sendPhoneMfaCode() {
    if (!mfaResolver || !firebaseAuth) return;
    const hint = mfaResolver.hints[mfaFactorIndex];
    if (!hint || hint.factorId !== PhoneMultiFactorGenerator.FACTOR_ID) return;
    setBusy(true);
    setError("");
    try {
      recaptchaRef.current?.clear();
      recaptchaRef.current = new RecaptchaVerifier(
        firebaseAuth,
        "mfa-recaptcha-container",
        { size: "invisible" },
      );
      const provider = new PhoneAuthProvider(firebaseAuth);
      const verificationId = await provider.verifyPhoneNumber(
        { multiFactorHint: hint, session: mfaResolver.session },
        recaptchaRef.current,
      );
      setPhoneVerificationId(verificationId);
      setSuccessMsg(t("login.mfaCodeSent"));
    } catch (e: any) {
      setError(mapAuthError(e));
      recaptchaRef.current?.clear();
      recaptchaRef.current = null;
    } finally {
      setBusy(false);
    }
  }

  async function resolveMfa(event: React.FormEvent) {
    event.preventDefault();
    if (!mfaResolver) return;
    const hint = mfaResolver.hints[mfaFactorIndex];
    if (!hint) return;
    setBusy(true);
    setError("");
    try {
      let assertion;
      if (hint.factorId === TotpMultiFactorGenerator.FACTOR_ID) {
        assertion = TotpMultiFactorGenerator.assertionForSignIn(
          hint.uid,
          mfaCode.trim(),
        );
      } else if (hint.factorId === PhoneMultiFactorGenerator.FACTOR_ID) {
        if (!phoneVerificationId) {
          setError(t("login.mfaSendFirst"));
          setBusy(false);
          return;
        }
        const credential = PhoneAuthProvider.credential(
          phoneVerificationId,
          mfaCode.trim(),
        );
        assertion = PhoneMultiFactorGenerator.assertion(credential);
      } else {
        setError(t("login.mfaUnsupported"));
        setBusy(false);
        return;
      }
      await mfaResolver.resolveSignIn(assertion);
      recaptchaRef.current?.clear();
      recaptchaRef.current = null;
    } catch (e: any) {
      setError(mapAuthError(e));
      setBusy(false);
    }
  }

  const selectedFactor = mfaResolver?.hints[mfaFactorIndex];

  return (
    <div className="auth-shell min-h-screen grid lg:grid-cols-[1fr_.8fr] bg-[var(--bg)]">
      <aside className="auth-visual hidden lg:flex paper-grid p-10 xl:p-16 flex-col justify-between border-e hairline">
        <Link to="/" className="focus-ring rounded-2xl w-fit">
          <Logo markSize={42} caption={t("brand.tagline")} />
        </Link>
        <div className="max-w-xl">
          <div className="eyebrow brand-text">{t("login.journey")}</div>
          <h1 className="text-5xl xl:text-6xl font-semibold tracking-[-0.05em] leading-[1.06] mt-4">
            {t("login.marketingLine1")}<br />{t("login.marketingLine2")}
          </h1>
          <p className="body-copy mt-5 text-base">{t("login.marketingBody")}</p>
        </div>
        <div className="text-xs muted">{t("login.privateNote")}</div>
      </aside>
      <main className="relative flex flex-col md:flex-row items-center justify-center gap-3 p-4 md:p-8 md:pt-16">
        <div className="self-end md:absolute md:top-4 md:end-4 flex items-center gap-2 public-bar__aside"><ThemeSwitcher compact /><LanguageSwitcher compact /></div>
        <Card className="auth-card w-full max-w-md">
          <CardContent className="p-6 md:p-8">
            <Button variant="ghost" asChild size="sm" className="-ms-2 mb-6">
              <Link to="/">
                <ArrowLeft size={15} className="directional-icon" />
                {t("login.home")}
              </Link>
            </Button>

            {mfaResolver ? (
              <>
                <div className="h-12 w-12 rounded-2xl tone-tile">
                  <ShieldCheck size={21} />
                </div>
                <h1 className="text-2xl font-semibold mt-5">{t("login.mfaTitle")}</h1>
                <p className="body-copy mt-2">{t("login.mfaDesc")}</p>

                <form onSubmit={resolveMfa} className="space-y-4 mt-5">
                  {mfaResolver.hints.length > 1 && (
                    <label className="block">
                      <span className="text-xs font-semibold">{t("login.mfaMethod")}</span>
                      <select
                        className="field mt-1.5"
                        value={mfaFactorIndex}
                        onChange={(event) => {
                          setMfaFactorIndex(Number(event.target.value));
                          setMfaCode("");
                          setPhoneVerificationId("");
                          setSuccessMsg("");
                          setError("");
                        }}
                      >
                        {mfaResolver.hints.map((hint, index) => (
                          <option value={index} key={hint.uid}>
                            {factorLabel(hint, t)}
                          </option>
                        ))}
                      </select>
                    </label>
                  )}

                  <div className="rounded-xl border hairline p-3 text-xs">
                    <div className="font-semibold">{factorLabel(selectedFactor!, t)}</div>
                    <div className="muted mt-1">{t("login.mfaMethodHint")}</div>
                  </div>

                  {selectedFactor?.factorId === PhoneMultiFactorGenerator.FACTOR_ID && (
                    <Button
                      type="button"
                      variant="secondary"
                      className="w-full"
                      disabled={busy}
                      onClick={sendPhoneMfaCode}
                    >
                      {phoneVerificationId ? t("login.mfaResendCode") : t("login.mfaSendCode")}
                    </Button>
                  )}
                  <div id="mfa-recaptcha-container" />

                  <label className="block">
                    <span className="text-xs font-semibold">{t("login.mfaCode")}</span>
                    <input
                      inputMode="numeric"
                      autoComplete="one-time-code"
                      required
                      value={mfaCode}
                      onChange={(e) => setMfaCode(e.target.value.replace(/\s/g, ""))}
                      className="field mt-1.5 text-center tracking-[0.22em]"
                      placeholder="000000"
                    />
                  </label>

                  {error && (
                    <div role="alert" className="text-xs p-3 rounded-lg bg-danger/10 text-danger border border-danger/20 leading-5">
                      {error}
                    </div>
                  )}
                  {successMsg && (
                    <div role="status" className="text-xs p-3 rounded-lg bg-success/10 text-success border border-success/20 flex items-start gap-2 leading-5">
                      <CheckCircle2 size={16} className="shrink-0 mt-0.5" />
                      <div>{successMsg}</div>
                    </div>
                  )}

                  <Button className="w-full" disabled={busy || !mfaCode.trim()}>
                    {busy ? <><InlineLoader size={16}/>{t("login.verifying")}</> : t("login.mfaVerify")}
                  </Button>
                  <Button type="button" variant="ghost" className="w-full" onClick={resetMfaChallenge} disabled={busy}>
                    {t("login.mfaCancel")}
                  </Button>
                </form>
              </>
            ) : (
              <>
                <div className="h-12 w-12 rounded-2xl tone-tile">
                  {mode === "forgot" ? <KeyRound size={20} /> : <LockKeyhole size={20} />}
                </div>
                <h1 className="text-2xl font-semibold mt-5">
                  {mode === "signup" ? t("login.signupTitle") : mode === "forgot" ? t("login.forgotTitle") : t("login.welcomeBack")}
                </h1>
                <p className="body-copy mt-2">
                  {mode === "signup" ? t("login.signupDesc") : mode === "forgot" ? t("login.forgotDesc") : t("login.signinDesc")}
                </p>

                {!configured && (
                  <div role="alert" className="mt-5 text-xs p-3 rounded-lg bg-danger/10 text-danger border border-danger/20 leading-5">
                    <strong>{t("login.notConfiguredTitle")}</strong><br />
                    {t("login.notConfiguredBody")}
                  </div>
                )}

                <form onSubmit={submit} className="space-y-4 mt-5">
                  {mode === "signup" && (
                    <div role="radiogroup" aria-label={t("login.accountType")} className="grid grid-cols-2 gap-2">
                      {(["student", "teacher"] as const).map((kind) => (
                        <button
                          key={kind}
                          type="button"
                          role="radio"
                          aria-checked={accountType === kind}
                          onClick={() => setAccountType(kind)}
                          className={`focus-ring min-h-11 rounded-xl border text-sm font-semibold ${accountType === kind ? "brand-soft-bg border-[var(--brand)] brand-text" : "hairline muted"}`}
                        >
                          {kind === "student" ? t("login.typeStudent") : t("login.typeTeacher")}
                        </button>
                      ))}
                    </div>
                  )}
                  {mode === "signup" && accountType === "teacher" && (
                    <>
                      <p className="text-xs leading-5 muted rounded-lg soft-bg p-3">{t("login.teacherNotice")}</p>
                      <label className="block">
                        <span className="text-xs font-semibold">{t("login.institution")}</span>
                        <input required minLength={2} maxLength={160} value={institution} onChange={(e) => setInstitution(e.target.value)} className="field mt-1.5" placeholder={t("login.institutionPlaceholder")} />
                      </label>
                      <label className="block">
                        <span className="text-xs font-semibold">{t("login.teacherNote")}</span>
                        <textarea maxLength={1000} value={teacherNote} onChange={(e) => setTeacherNote(e.target.value)} className="field mt-1.5 min-h-20 resize-y" placeholder={t("login.teacherNotePlaceholder")} />
                      </label>
                    </>
                  )}
                  {mode === "signup" && (
                    <label className="block">
                      <span className="text-xs font-semibold">{t("login.name")}</span>
                      <input autoComplete="name" required value={name} onChange={(e) => setName(e.target.value)} className="field mt-1.5" placeholder={t("login.namePlaceholder")} />
                    </label>
                  )}
                  <label className="block">
                    <span className="text-xs font-semibold">{t("login.emailLabel")}</span>
                    <input autoComplete="email" type="email" required value={email} onChange={(e) => setEmail(e.target.value)} className="field mt-1.5" placeholder="name@example.com" />
                  </label>

                  {mode !== "forgot" && (
                    <div className="block">
                      <div className="flex items-center justify-between">
                        <label htmlFor="login-password" className="text-xs font-semibold">{t("login.passwordLabel")}</label>
                        {mode === "login" && (
                          <button type="button" onClick={() => { setMode("forgot"); setError(""); setSuccessMsg(""); }} className="text-meta brand-text hover:underline">
                            {t("login.forgotPassword")}
                          </button>
                        )}
                      </div>
                      <input id="login-password" autoComplete={mode === "signup" ? "new-password" : "current-password"} type="password" required value={password} onChange={(e) => setPassword(e.target.value)} className="field mt-1.5" placeholder="••••••••" />
                    </div>
                  )}

                  {error && (
                    <div role="alert" className="text-xs p-3 rounded-lg bg-danger/10 text-danger border border-danger/20 leading-5">{error}</div>
                  )}
                  {successMsg && (
                    <div role="status" className="text-xs p-3 rounded-lg bg-success/10 text-success border border-success/20 flex items-start gap-2 leading-5">
                      <CheckCircle2 size={16} className="shrink-0 mt-0.5" />
                      <div>{successMsg}</div>
                    </div>
                  )}

                  <Button className="w-full" disabled={busy || !configured}>
                    {busy ? <><InlineLoader size={16}/>{t("login.verifying")}</> : mode === "signup" ? t("login.createAccount") : mode === "forgot" ? t("login.sendReset") : t("login.submit")}
                  </Button>
                </form>

                <div className="mt-5 space-y-2">
                  {mode === "login" ? (
                    <div className="flex items-center justify-between text-xs">
                      <span className="muted">{t("login.noAccount")}</span>
                      <button type="button" onClick={() => { setMode("signup"); setError(""); setSuccessMsg(""); }} className="focus-ring font-semibold brand-text py-1 px-2 rounded-lg">
                        {t("login.newStudentAccount")}
                      </button>
                    </div>
                  ) : (
                    <div className="text-center">
                      <button type="button" onClick={() => { setMode("login"); setError(""); setSuccessMsg(""); }} className="focus-ring text-xs font-semibold brand-text py-1 px-2 rounded-lg">
                        {t("login.backToSignIn")}
                      </button>
                    </div>
                  )}
                </div>

                {mode === "login" && <LinkedSignInButtons />}

                {demoAvailable && mode === "login" && (
                  /* A walkthrough entry that needs no account. It opens an
                     isolated tenant of synthetic academic work — no real
                     institution data is reachable from it. */
                  <div className="mt-5 pt-4 border-t hairline flex justify-center">
                    {/* زر نصّي واضح: الأيقونة وحدها لا يفهمها الزائر الجديد. */}
                    <button
                      type="button"
                      disabled={demoBusy}
                      title={`${t("demo.enter")} — ${t("demo.enterHint")}`}
                      onClick={async () => {
                        setDemoBusy(true);
                        setError("");
                        try {
                          await startDemo();
                        } catch {
                          setError(t("demo.enterFailed"));
                        } finally {
                          setDemoBusy(false);
                        }
                      }}
                      className="focus-ring min-h-11 w-full inline-flex items-center justify-center gap-2 px-4 rounded-xl border border-[var(--line)] bg-[var(--panel-2)] text-sm font-semibold brand-text hover:bg-[var(--brand-soft)] disabled:opacity-60"
                    >
                      {demoBusy ? <InlineLoader size={16}/> : <FlaskConical className="w-4 h-4" aria-hidden="true"/>}
                      <span>{t("demo.tryNoAccount")}</span>
                    </button>
                  </div>
                )}
              </>
            )}
          </CardContent>
        </Card>
      </main>
    </div>
  );
}
