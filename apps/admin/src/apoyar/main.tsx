import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import { createRoot } from 'react-dom/client';
import type { SupabaseClient, User } from '@supabase/supabase-js';
import type { Stripe } from '@stripe/stripe-js';
import { donorClient, donorConfig, DonorApi } from './api';
import { targetFrom } from './model';
import { Flow } from './flow';
import './style.css';

const config = donorConfig(import.meta.env);
const client = config && donorClient(config);
const returnPath = '/apoyar/';
const savedTarget = 'dopmi-apoyos-return';
const here = new URL(location.href);
const code = here.searchParams.get('code');
const authFailure = here.searchParams.has('error') || here.hash.length > 0;
const fromOAuth = !!code || authFailure;
const requested = fromOAuth ? sessionStorage.getItem(savedTarget) || '' : here.search;
const target = targetFrom(requested);
if (fromOAuth) {
  history.replaceState(null, '', returnPath + (target ? requested : ''));
  sessionStorage.removeItem(savedTarget);
}
let stripePromise: Promise<Stripe> | undefined;
async function stripeSdk() {
  const load = async () => {
    const { loadStripe } = await import('@stripe/stripe-js/pure');
    const sdk = config && await loadStripe(config.stripeKey, { locale: 'es' });
    if (!sdk) throw new Error('No pudimos conectar con Stripe. Vuelve a intentarlo.');
    return sdk;
  };
  stripePromise ??= load().catch(e => { stripePromise = undefined; throw e; });
  return stripePromise;
}
function Login({ db }: { db: SupabaseClient }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState('');
  async function login(e: FormEvent) {
    e.preventDefault(); setBusy(true); setMsg('');
    try {
      const result = await db.auth.signInWithPassword({ email: email.trim(), password });
      if (result.error) throw result.error;
    } catch { setMsg('No pudimos iniciar sesión. Revisa tus datos o usa el proveedor con el que entras a Dopmi.'); }
    finally { setBusy(false); }
  }
  async function oauth(provider: 'apple' | 'google') {
    setBusy(true); setMsg('');
    try {
      sessionStorage.setItem(savedTarget, requested);
      const { error } = await db.auth.signInWithOAuth({ provider, options: { redirectTo: location.origin + returnPath } });
      if (error) throw error;
    } catch { setBusy(false); setMsg('No pudimos abrir el proveedor de acceso. Intenta de nuevo.'); }
  }
  return <><h1>Entra a Dopmi</h1><p>Usa la cuenta con la que quieres hacer tu aportación.</p>
    <form onSubmit={login}>
      <label>Correo electrónico<input type="email" autoComplete="username" required value={email} onChange={e => setEmail(e.target.value)} /></label>
      <label>Contraseña<input type="password" autoComplete="current-password" required value={password} onChange={e => setPassword(e.target.value)} /></label>
      <button disabled={busy}>Iniciar sesión</button>
    </form>
    <div className="providers"><button type="button" className="secondary" disabled={busy} onClick={() => oauth('google')}>Continuar con Google</button>
      <button type="button" className="secondary" disabled={busy} onClick={() => oauth('apple')}>Continuar con Apple</button></div>
    {msg && <p role="alert">{msg}</p>}
  </>;
}

function Page() {
  const [user, setUser] = useState<User | null>(null);
  const [loading, setLoading] = useState(true);
  const [notice, setNotice] = useState('');
  const api = useMemo(() => client && config && user ? new DonorApi(client, user.id, config.live) : null, [user?.id]);
  const signOut = useCallback(async () => { if (client) await client.auth.signOut({ scope: 'local' }); }, []);
  useEffect(() => {
    if (!client || !target) return;
    const db = client;
    let active = true;
    let epoch = 0;
    const check = async () => {
      const run = ++epoch;
      const { data: session } = await db.auth.getSession();
      const verified = session.session ? (await db.auth.getUser()).data.user : null;
      if (active && epoch === run) {
        setUser(verified?.email_confirmed_at ? verified : null); setLoading(false);
        if (verified && !verified.email_confirmed_at) setNotice('Confirma tu correo en Dopmi antes de aportar.');
      }
    };
    let subscription: ReturnType<typeof db.auth.onAuthStateChange>['data']['subscription'] | undefined;
    (async () => {
      if (code) {
        const { error } = await db.auth.exchangeCodeForSession(code);
        if (error && active) setNotice('El acceso venció. Vuelve a iniciar sesión desde este navegador.');
      } else if (authFailure && active) setNotice('No se completó el acceso. Puedes intentarlo de nuevo.');
      if (!active) return;
      subscription = db.auth.onAuthStateChange((event) => {
        if (event === 'SIGNED_OUT') { ++epoch; setUser(null); }
        // Avoid calling Supabase auth while its state-change callback holds the lock.
        if (['SIGNED_IN', 'SIGNED_OUT', 'USER_UPDATED', 'INITIAL_SESSION'].includes(event)) setTimeout(() => { if (active) void check(); }, 0);
      }).data.subscription;
      await check();
    })().catch(() => { if (active) { setLoading(false); setNotice('No pudimos verificar tu sesión. Recarga para continuar.'); } });
    return () => { active = false; subscription?.unsubscribe(); };
  }, []);
  return <main>
    <header><img src="/dopmi-wordmark.png" alt="Dopmi" />{user && <button className="textBtn" onClick={signOut}>Cerrar sesión</button>}</header>
    <article>
      {!target ? <><h1>Elige un apoyo en Dopmi</h1><p>Desde un caso, un gasto aprobado o Guardián, abre el enlace para continuar aquí.</p></> :
       !config || !client ? <><h1>Apoyos en Dopmi</h1><p>Los pagos todavía no están disponibles en este sitio.</p></> :
       <>{!config.live && <p className="test">Modo de prueba</p>}{notice && <p role="status">{notice}</p>}
         {loading ? <p>Verificando tu cuenta…</p> : !user || !api ? <Login db={client} /> :
           <><p className="identity">Tu cuenta · {user.email}</p><Flow key={user.id} api={api} target={target} sdk={stripeSdk} /></>}
       </>}
    </article>
    <footer><a href="https://dopmi.org/privacy-policy" rel="noreferrer">Aviso de privacidad</a></footer>
  </main>;
}
createRoot(document.getElementById('root')!).render(<Page />);
