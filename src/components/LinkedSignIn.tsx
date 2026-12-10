/**
 * «حسابٌ واحد»: الدخول بحساب أبل أو قوقل المربوط بحساب AcademicOS قائم.
 *
 * - LinkedSignInButtons: زرّا الدخول في شاشة الدخول (يظهران فقط إن ضُبط المزوّد في الخادم).
 * - IdentityReturnPage: صفحة العودة من أبل وقوقل (/auth/identity/:provider/return).
 * - LinkedAccountsCard: الربط وإلغاؤه في الإعدادات ← الأمان.
 *
 * لا تظهر في تطبيق Mac ولا Android ولا في iPhone أقدم من iOS 17.4 (identitySurface).
 */
import React, { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useLocation, useNavigate } from "react-router";
import { CheckCircle2, Link2 } from "lucide-react";
import { useAuth } from "../contexts/AuthContext";
import { useI18n } from "../lib/i18n";
import {
  IDENTITY_PROVIDERS,
  IDENTITY_SUCCESS,
  isIdentityProvider,
  type IdentityOutcome,
  type IdentityProvider,
} from "../lib/linked-sign-in";
import {
  completeIdentityReturn,
  confirmIdentityLink,
  currentIdentityEnv,
  fetchIdentityLinks,
  fetchIdentityProviders,
  forgetLinkedProvider,
  readLinkedProviders,
  rememberLinkedProvider,
  visibleSignInProviders,
  writeLinkedProviders,
  identityNoticeSearch,
  identitySurface,
  linkingView,
  outcomeOf,
  parseIdentityNotice,
  redeemIdentityTicket,
  startIdentityFlow,
  takeBind,
  takeCapturedReturn,
  unlinkIdentity,
  type IdentityStartResult,
} from "../lib/linked-sign-in-client";
import { AppDialog } from "./AppDialog";
import { Card, CardContent } from "./ui/card";
import { Button } from "./ui/button";
import { InlineLoader } from "./ui/AcademicLoader";

type Notice = { outcome: IdentityOutcome; provider: IdentityProvider | null };

function useIdentityText() {
  const { t } = useI18n();
  return useCallback(
    (outcome: IdentityOutcome, provider: IdentityProvider | null) => {
      const name = provider
        ? t(`identity.provider.${provider}`)
        : `${t("identity.provider.apple")} / ${t("identity.provider.google")}`;
      return t(`identity.outcome.${outcome}`).split("{provider}").join(name);
    },
    [t],
  );
}

function NoticeBox({ notice }: { notice: Notice | null }) {
  const text = useIdentityText();
  if (!notice) return null;
  const ok = IDENTITY_SUCCESS.includes(notice.outcome);
  return ok ? (
    <div role="status" className="text-xs p-3 rounded-lg bg-success/10 text-success border border-success/20 flex items-start gap-2 leading-5">
      <CheckCircle2 size={16} className="shrink-0 mt-0.5" />
      <div>{text(notice.outcome, notice.provider)}</div>
    </div>
  ) : (
    <div role="alert" className="text-xs p-3 rounded-lg bg-danger/10 text-danger border border-danger/20 leading-5">
      {text(notice.outcome, notice.provider)}
    </div>
  );
}

/** علامتا المزوّدَين. أبل بلون النص، وقوقل بألوانها الأربعة من رموز --idp-g-*. */
export function ProviderMark({ provider }: { provider: IdentityProvider }) {
  if (provider === "apple")
    return (
      <svg aria-hidden="true" viewBox="0 0 24 24" width="18" height="18" fill="currentColor" focusable="false">
        <path d="M16.365 1.43c0 1.14-.493 2.27-1.177 3.08-.744.9-1.99 1.57-2.987 1.57-.12 0-.23-.02-.3-.03-.01-.06-.04-.22-.04-.39 0-1.15.572-2.27 1.206-2.98.804-.94 2.142-1.64 3.248-1.68.03.13.05.28.05.43zm4.565 15.71c-.03.07-.463 1.58-1.518 3.12-.945 1.34-1.94 2.71-3.43 2.71-1.517 0-1.9-.88-3.63-.88-1.698 0-2.302.91-3.67.91-1.377 0-2.332-1.26-3.428-2.8-1.287-1.82-2.323-4.63-2.323-7.28 0-4.28 2.797-6.55 5.552-6.55 1.448 0 2.675.95 3.6.95.865 0 2.222-1.01 3.902-1.01.613 0 2.886.06 4.374 2.19-.13.09-2.383 1.37-2.383 4.19 0 3.26 2.854 4.42 2.955 4.45z" />
      </svg>
    );
  return (
    <svg aria-hidden="true" viewBox="0 0 48 48" width="18" height="18" focusable="false">
      <path className="idp-g-red" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" />
      <path className="idp-g-blue" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" />
      <path className="idp-g-yellow" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" />
      <path className="idp-g-green" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" />
    </svg>
  );
}

function ProviderButton({
  provider,
  label,
  busy,
  disabled,
  onClick,
}: {
  provider: IdentityProvider;
  label: string;
  busy: boolean;
  disabled: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      className={`idp-button idp-button--${provider} focus-ring`}
      onClick={onClick}
      disabled={disabled}
      aria-busy={busy || undefined}
      data-provider={provider}
    >
      {busy ? <InlineLoader size={16} /> : <ProviderMark provider={provider} />}
      <span>{label}</span>
    </button>
  );
}

/** يقرأ ?idp=… من العنوان مرةً ثم يمحوه. */
function useUrlNotice(): [Notice | null, (value: Notice | null) => void] {
  const location = useLocation();
  const navigate = useNavigate();
  const [notice, setNotice] = useState<Notice | null>(null);
  useEffect(() => {
    const parsed = parseIdentityNotice(location.search);
    if (!parsed) return;
    setNotice(parsed);
    const params = new URLSearchParams(location.search);
    params.delete("idp");
    params.delete("provider");
    const rest = params.toString();
    navigate({ pathname: location.pathname, search: rest ? `?${rest}` : "", hash: location.hash }, { replace: true });
  }, [location.search, location.pathname, location.hash, navigate]);
  return [notice, setNotice];
}

/** يحوّل تذكرة ورقة التطبيق إلى دخول. */
async function signInWithNativeTicket(
  provider: IdentityProvider,
  result: Extract<IdentityStartResult, { kind: "native-ticket" }>,
  signIn: (token: string) => Promise<void>,
): Promise<IdentityOutcome> {
  const redeemed = await redeemIdentityTicket(result.ticket, result.verifier);
  const token = String(redeemed.data?.customToken || "");
  if (!redeemed.ok || !token) {
    const outcome = outcomeOf(redeemed);
    if (outcome === "not-linked") forgetLinkedProvider(provider);
    return outcome;
  }
  try {
    await signIn(token);
    rememberLinkedProvider(provider);
    return "signed-in";
  } catch {
    return "failed";
  }
}

/* ── شاشة الدخول ───────────────────────────────────────────────────────────────── */
export function LinkedSignInButtons() {
  const { t } = useI18n();
  const { signInWithLinkedToken } = useAuth();
  const surface = useMemo(() => identitySurface(currentIdentityEnv()), []);
  const [enabled, setEnabled] = useState<Record<IdentityProvider, boolean>>({ apple: false, google: false });
  const [busy, setBusy] = useState<IdentityProvider | null>(null);
  const [notice, setNotice] = useUrlNotice();

  useEffect(() => {
    if (surface === "none") return;
    let cancelled = false;
    void fetchIdentityProviders().then((result) => {
      if (cancelled || !result.ok) return;
      setEnabled({ apple: result.data?.apple === true, google: result.data?.google === true });
    });
    return () => {
      cancelled = true;
    };
  }, [surface]);

  // قرار المالك: الأزرار لا تظهر إلا لمزوّدٍ مربوطٍ بحسابٍ على هذا الجهاز (علامة محلية، أسماء فقط).
  const [linkedHere, setLinkedHere] = useState<IdentityProvider[]>(() => readLinkedProviders());
  const shown = visibleSignInProviders(surface, enabled, linkedHere);

  async function start(provider: IdentityProvider) {
    setBusy(provider);
    setNotice(null);
    const result = await startIdentityFlow("signin", provider, { surface });
    if (result.kind === "navigating") return;
    if (result.kind === "outcome") {
      setNotice({ outcome: result.outcome, provider });
      setBusy(null);
      return;
    }
    const outcome = await signInWithNativeTicket(provider, result, signInWithLinkedToken);
    if (outcome !== "signed-in") {
      setNotice({ outcome, provider });
      setLinkedHere(readLinkedProviders());
    }
    setBusy(null);
  }

  if (!shown.length && !notice) return null;
  return (
    <div className="mt-5 space-y-3" data-testid="linked-sign-in">
      {shown.length > 0 && (
        <>
          <div className="idp-divider">{t("identity.or")}</div>
          <div className="idp-buttons">
            {shown.map((provider) => (
              <ProviderButton
                key={provider}
                provider={provider}
                label={t(provider === "apple" ? "identity.signinApple" : "identity.signinGoogle")}
                busy={busy === provider}
                disabled={busy !== null}
                onClick={() => void start(provider)}
              />
            ))}
          </div>
        </>
      )}
      <NoticeBox notice={notice} />
    </div>
  );
}

/* ── صفحة العودة من أبل وقوقل ──────────────────────────────────────────────────── */
export function IdentityReturnPage() {
  const { t } = useI18n();
  const navigate = useNavigate();
  const { user, loading, signInWithLinkedToken } = useAuth();
  const started = useRef(false);
  const [pendingLink, setPendingLink] = useState<{ ticket: string; provider: IdentityProvider } | null>(null);

  const go = useCallback(
    (path: string, outcome: IdentityOutcome, provider: IdentityProvider | null) => {
      // الخادم قال «غير مربوط»: الجهاز ينسى هذا المزوّد فيختفي زرّه.
      if (outcome === "not-linked" && provider) forgetLinkedProvider(provider);
      navigate(`${path}${identityNoticeSearch(outcome, provider)}`, { replace: true });
    },
    [navigate],
  );

  useEffect(() => {
    if (started.current) return;
    started.current = true;
    void (async () => {
      const value = takeCapturedReturn();
      if (!value) return go("/login", "expired", null);
      const provider = value.provider;
      let bind = "";
      try {
        bind = takeBind(window.sessionStorage);
      } catch {
        bind = "";
      }
      const result = await completeIdentityReturn(value, bind);
      const redirect = String(result.data?.redirect || "");
      if (redirect) {
        /* ورقة تطبيق iPhone: النتيجة في «#» صفحة نهايةٍ على نطاقنا يلتقطها التطبيق. */
        let target: URL | null = null;
        try {
          target = new URL(redirect);
        } catch {
          target = null;
        }
        if (target && target.origin === window.location.origin && target.pathname === "/app-handoff/done") {
          window.location.replace(target.toString());
          return;
        }
        return go("/login", "failed", provider);
      }
      const outcome = outcomeOf(result);
      const kind = result.data?.kind === "link" ? "link" : "signin";
      const ticket = String(result.data?.ticket || "");
      if (outcome !== "continue" || !ticket) return go(kind === "link" ? "/app/settings" : "/login", outcome, provider);
      if (kind === "link") {
        setPendingLink({ ticket, provider });
        return;
      }
      const redeemed = await redeemIdentityTicket(ticket);
      const token = String(redeemed.data?.customToken || "");
      if (!redeemed.ok || !token) return go("/login", outcomeOf(redeemed), provider);
      try {
        await signInWithLinkedToken(token);
        rememberLinkedProvider(provider);
      } catch {
        return go("/login", "failed", provider);
      }
      navigate("/app", { replace: true });
    })();
  }, [go, navigate, signInWithLinkedToken]);

  /* الربط يُؤكَّد بجلسة الحساب نفسه بعد أن تُستعاد. */
  useEffect(() => {
    if (!pendingLink || loading) return;
    const { ticket, provider } = pendingLink;
    setPendingLink(null);
    if (!user) return void go("/login", "session-ended", provider);
    void confirmIdentityLink(ticket).then((result) => {
      const outcome = outcomeOf(result);
      if (outcome === "linked" || outcome === "already-linked") rememberLinkedProvider(provider);
      go("/app/settings", outcome, provider);
    });
  }, [pendingLink, loading, user, go]);

  return (
    <main className="min-h-screen grid place-items-center p-6 bg-[var(--bg)]" aria-busy="true">
      <div className="flex items-center gap-3 text-sm muted" role="status">
        <InlineLoader size={18} />
        <span>{t("identity.outcome.continue")}</span>
      </div>
    </main>
  );
}

/* ── الإعدادات ← الأمان ─────────────────────────────────────────────────────────── */
type LinkRow = { provider: IdentityProvider; label: string; linkedAt: string; lastUsedAt: string | null };

export function LinkedAccountsCard({ className = "" }: { className?: string }) {
  const { t } = useI18n();
  const { confirmPassword } = useAuth();
  const surface = useMemo(() => identitySurface(currentIdentityEnv()), []);
  const [state, setState] = useState<{
    loaded: boolean;
    available: boolean;
    reason: IdentityOutcome | null;
    providers: Record<IdentityProvider, boolean>;
    links: LinkRow[];
  }>({ loaded: false, available: false, reason: null, providers: { apple: false, google: false }, links: [] });
  const [busy, setBusy] = useState<IdentityProvider | null>(null);
  const [notice, setNotice] = useUrlNotice();
  const [passwordFor, setPasswordFor] = useState<IdentityProvider | null>(null);
  const [password, setPassword] = useState("");
  const [unlinkFor, setUnlinkFor] = useState<IdentityProvider | null>(null);

  const load = useCallback(async () => {
    const result = await fetchIdentityLinks();
    if (!result.ok) return setState((s) => ({ ...s, loaded: true }));
    const data = result.data || {};
    const rows: LinkRow[] = Array.isArray(data.links) ? data.links.filter((row: any) => isIdentityProvider(row?.provider)) : [];
    writeLinkedProviders(rows.map((row) => row.provider));
    setState({
      loaded: true,
      available: data.available === true,
      reason: typeof data.reason === "string" ? (data.reason as IdentityOutcome) : null,
      providers: { apple: data.providers?.apple === true, google: data.providers?.google === true },
      links: rows,
    });
  }, []);

  useEffect(() => {
    if (surface === "none") return;
    void load();
  }, [surface, load]);

  async function link(provider: IdentityProvider, forceRefresh = false) {
    setBusy(provider);
    setNotice(null);
    const result = await startIdentityFlow("link", provider, { surface, forceRefresh });
    if (result.kind === "navigating") return;
    if (result.kind === "outcome") {
      if (result.outcome === "password-required" && !forceRefresh) {
        setPassword("");
        setPasswordFor(provider);
      } else setNotice({ outcome: result.outcome, provider });
      setBusy(null);
      return;
    }
    const confirmed = await confirmIdentityLink(result.ticket, result.verifier);
    setNotice({ outcome: outcomeOf(confirmed), provider });
    setBusy(null);
    await load();
  }

  async function submitPassword() {
    const provider = passwordFor;
    if (!provider || !password) return;
    setBusy(provider);
    try {
      await confirmPassword(password);
    } catch (error: any) {
      const code = String(error?.code || "");
      setNotice({ outcome: code === "auth/too-many-requests" ? "too-many" : "password-wrong", provider });
      setBusy(null);
      setPasswordFor(null);
      setPassword("");
      return;
    }
    setPasswordFor(null);
    setPassword("");
    await link(provider, true);
  }

  async function unlink() {
    const provider = unlinkFor;
    if (!provider) return;
    setBusy(provider);
    const result = await unlinkIdentity(provider);
    if (result.ok) forgetLinkedProvider(provider);
    setUnlinkFor(null);
    setNotice({ outcome: result.ok ? "unlinked" : outcomeOf(result), provider });
    setBusy(null);
    await load();
  }

  // قاعدة المالك: من لا يحقّ له الربط لا يرى واجهته أصلاً؛ سطرٌ واحد على الأكثر إن وُجدت رسالة.
  const view = linkingView({
    surface,
    loaded: state.loaded,
    available: state.available,
    reason: state.reason,
    enabled: state.providers,
    hasNotice: Boolean(notice),
  });
  if (view === "hidden") return null;
  if (view === "notice-only")
    return (
      <div className={className}>
        <NoticeBox notice={notice} />
      </div>
    );
  const linked = new Map(state.links.map((row) => [row.provider, row]));
  const rows = IDENTITY_PROVIDERS.filter((provider) => state.providers[provider] || linked.has(provider));

  return (
    <Card className={className}>
      <CardContent>
        <div className="flex items-center gap-2">
          <Link2 size={17} className="brand-text" />
          <h2 className="section-title">{t("identity.cardTitle")}</h2>
        </div>
        <p className="body-copy mt-3">{t("identity.cardNote")}</p>
        {rows.length > 0 && (
          <ul className="mt-4 space-y-2">
            {rows.map((provider) => {
              const row = linked.get(provider);
              return (
                <li key={provider} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border hairline p-3">
                  <div className="flex items-center gap-2 min-w-0">
                    <ProviderMark provider={provider} />
                    <span className="text-sm font-semibold">{t(`identity.provider.${provider}`)}</span>
                    {row && (
                      <>
                        <span className="status-pill tone-chip" data-tone="success">{t("identity.linked")}</span>
                        <span className="text-meta muted truncate" dir="ltr">{row.label}</span>
                      </>
                    )}
                  </div>
                  {row ? (
                    <Button variant="outline" size="sm" disabled={busy !== null} onClick={() => setUnlinkFor(provider)}>
                      {t("identity.unlink")}
                    </Button>
                  ) : (
                    <ProviderButton
                      provider={provider}
                      label={t(provider === "apple" ? "identity.linkApple" : "identity.linkGoogle")}
                      busy={busy === provider}
                      disabled={busy !== null}
                      onClick={() => void link(provider)}
                    />
                  )}
                </li>
              );
            })}
          </ul>
        )}
        <div className="mt-3">
          <NoticeBox notice={notice} />
        </div>
      </CardContent>
      <AppDialog
        open={passwordFor !== null}
        title={t("identity.passwordTitle")}
        description={t("identity.passwordPrompt").split("{provider}").join(passwordFor ? t(`identity.provider.${passwordFor}`) : "")}
        inputMode="password"
        value={password}
        onValueChange={setPassword}
        confirmLabel={t("identity.confirm")}
        busy={busy !== null}
        onCancel={() => {
          setPasswordFor(null);
          setPassword("");
        }}
        onConfirm={submitPassword}
      />
      <AppDialog
        open={unlinkFor !== null}
        title={t("identity.unlinkTitle")}
        description={t("identity.unlinkPrompt")}
        confirmLabel={t("identity.unlink")}
        danger
        busy={busy !== null}
        onCancel={() => setUnlinkFor(null)}
        onConfirm={unlink}
      />
    </Card>
  );
}
