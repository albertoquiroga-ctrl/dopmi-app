import { createReportModerationApi, type ReportModerationApi } from './reportModeration';
import { createGrowthApi, type GrowthApi } from './growthApi';
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { supportRequests, type SupportPage } from './supportApi';
import { createAdoptionReportReader, type AdoptionReportReader } from './adoptionReportApi';
import { createStoreCatalogApi, type StoreCatalogApi } from './StoreCatalog';
import { createVideoModerationApi, type VideoModerationApi } from './VideoModeration';
import { createAdminPushApi, revokeAdminPushOnLogout, type AdminPushApi } from './adminPush';
import { adminQueueUrl, queueFromUrl, storeOAuthQueue, takeOAuthQueue } from './adminPushRoutes';

export type AdminUser = {
  id: string; display_name: string; email: string | null; phone: string; city: string;
  active_mode: 'donor' | 'rescuer'; account_status: 'active' | 'suspended';
  created_at: string; email_confirmed_at: string | null; last_sign_in_at: string | null;
};
export type UserPage = { total: number; users: AdminUser[] };
export type Adoption = {
  id: string; owner_id: string; pet_name: string; species: string; sex: string; age_months: number; size: string;
  breed: string; city: string; region: string; story: string; special_care: string; publisher_name: string; publisher_bio: string;
  vaccinated: boolean | null; sterilized: boolean | null; social_dogs: boolean | null; social_cats: boolean | null; social_children: boolean | null;
  photos: string[]; status: string; version: number; review_feedback: string; submitted_at: string | null; updated_at: string;
};
export type Review = { id: string; decision: string; feedback: string; version: number; created_at: string };
export type RescueRecord = { id: string; owner_id: string; kind: string; parent_id: string | null; public_data: Record<string,unknown>; private_data: Record<string,string>; files: { path: string; role: string }[]; status: string; version: number; feedback: string; reimbursable_cents: number; urgent: boolean; priority_reason: string; submitted_at: string | null; updated_at: string; approved_snapshot?: Record<string,unknown> | null; approved_at?: string | null; submission_id?: string; review_kind?: 'initial' | 'revision'; revision_id?: string; revision_version?: number; reason?: string };
export type NeedCommentInput = { target_kind: 'planned' | 'expense'; target_id: string; target_version: number; body: string };
export type NeedComment = NeedCommentInput & { id: string; request_id: string; case_id: string; case_version: number; target_title: string; created_at: string };
export type NeedCommentResult = { request_id: string; record_id: string; case_version: number; comments: NeedComment[] };
export type InitialCasePacket = { id: string; case_version: number; source_case_version: number; expense_ids: string[] };
export type RescueDetail = { record: RescueRecord; verified: boolean; case_status: string | null; history: { id: string; action: string; feedback: string; version: number; created_at: string; reimbursable_cents: number; urgent: boolean }[]; expenses?: { total: number; page: number; items: RescueRecord[] }; need_comments?: NeedComment[]; initial_packet?: InitialCasePacket | null };
export type RescueDecision = { decision: string; note: string; amount_cents: number; is_urgent: boolean; urgency_note: string; publish_content: boolean };
export type InitialExpenseReview = { expense_id: string; expense_version: number; amount_cents: number; is_urgent: boolean; urgency_note: string; publish_content: boolean };
export type InitialCaseDecision = { submission_id: string; decision: string; note: string; publish_content: boolean; expense_reviews: InitialExpenseReview[]; request_id: string };
export type InitialCaseDecisionResult = { request_id: string; submission_id: string; record_id: string; case_version: number; decision: string; record: RescueRecord; expenses: RescueRecord[] };
export type CaseRevision = { id: string; case_id: string; owner_id: string; base_case_version: number; version: number; status: string; reason: string; submitted_at: string | null; updated_at: string };
export type CaseRevisionExpense = RescueRecord & { financial_locked: boolean; financial_inactive: boolean; locked_fields: string[]; review_amount_cents: number };
export type CaseRevisionPacket = { revision: CaseRevision; record: RescueRecord; base_record: RescueRecord; public_version_visible: boolean; publication_blockers: string[]; expenses: { total: number; page: number; items: CaseRevisionExpense[] }; expense_ids: string[]; expense_versions: Record<string, number>; need_comments: NeedComment[]; preserved_media: { id: string; parent_id: string; purpose: string }[] };
export type CaseRevisionDecision = Omit<InitialCaseDecision, 'submission_id'>;
export type CaseRevisionDecisionResult = CaseRevisionPacket & { request_id: string; decision: string; revision_id: string; revision_version: number };
export type CaseRevisionCommentResult = NeedCommentResult & { revision_id: string; revision_version: number };
export type Contribution = {
  id: string;
  donor_id: string;
  donor_name: string;
  donor_email: string | null;
  status: 'pending' | 'allocated' | 'partial' | 'unassigned' | 'canceled' | 'refunded';
  expense_title: string;
  payment_status: string;
  transfer_status: string;
  refund_status: string;
  processor: string;
  stripe_charge_id: string | null;
  stripe_transfer_id: string | null;
  gross_cents: number;
  platform_fee_cents: number;
  stripe_fee_cents: number | null;
  net_cents: number | null;
  allocated_cents: number;
  refund_cents: number;
  created_at: string;
  updated_at: string;
  processed_at: string | null;
};
export type ContentReport = { id:string; target_type:'adoption'|'case'|'rescuer'; target_id:string; reason:string; details:string; status:string; resolution:string; created_at:string; updated_at:string };
export type CaseUpdate = { id:string; case_id:string; owner_id:string; body:string; photos:string[]; status:string; version:number; review_feedback:string; submitted_at:string|null; created_at:string };
export type ProfileFeedbackField = 'display_name' | 'bio' | 'city' | 'region' | 'instagram_url' | 'facebook_url' | 'avatar_path' | 'public_email' | 'public_phone' | 'public_address' | 'website_url' | 'contact_consent';
export type ProfileFieldFeedback = Partial<Record<ProfileFeedbackField, string>>;
export function validateProfileFieldFeedback(feedback: ProfileFieldFeedback): void {
  // PostgreSQL jsonb::text inserts spaces after separators and counts Unicode characters.
  const jsonText = '{' + Object.entries(feedback).map(([key, value]) => `${JSON.stringify(key)}: ${JSON.stringify(value)}`).join(', ') + '}';
  if (Array.from(jsonText).length > 5000) throw Object.assign(new Error('Reduce los comentarios por campo a un total de 5000 caracteres.'), { code: 'profile_field_feedback_limit' });
}
export type RescuerPublicProfile = { owner_id:string; display_name:string; bio:string; city:string; region:string; instagram_url:string; facebook_url:string; avatar_path:string; status:string; version:number; review_feedback:string; submitted_at:string|null; updated_at:string; public_email?:string; public_phone?:string; public_address?:string; website_url?:string; contact_consent?:boolean; contact_publication_enabled?:boolean; field_feedback?:ProfileFieldFeedback; approved_snapshot?:Partial<RescuerPublicProfile> };
export const adoptionStatus: Record<string, string> = { submitted: 'En revisión', published: 'Publicadas', changes_requested: 'Con correcciones', rejected: 'No aprobadas', adopted: 'Adopciones realizadas', archived: 'Retiradas', draft: 'Borradores' };
export type AdminEnvironment = 'test' | 'production';
export type FirstPublicationSummary = {
  generated_at: string;
  window_started_at: string;
  accounts_created: number;
  rescuer_mode_accounts: number;
  authors_with_drafts: number;
  authors_with_photo: number;
  authors_with_submissions: number;
  authors_with_publications: number;
  first_reviews_pending: number;
  oldest_first_review_hours: number | null;
  stalled_draft_authors: number;
};
export type AdminApi = Partial<ReportModerationApi> & {
  adoptionReport?: AdoptionReportReader;
  growth?: GrowthApi;
  readonly environment?: AdminEnvironment;
  storeCatalog?: StoreCatalogApi;
  videoModeration?: VideoModerationApi;
  pushNotifications?: AdminPushApi;
  listSupportRequests?: (page: number) => Promise<SupportPage>;
  supportAttachmentUrl?: (path: string) => Promise<string>;
  session: () => Promise<boolean>;
  watch: (onChange: () => void) => () => void;
  login: (email: string, password: string) => Promise<void>;
  loginWithGoogle?: () => Promise<void>;
  logout: () => Promise<void>;
  isAdmin: () => Promise<boolean>;
  firstPublicationSummary?: () => Promise<FirstPublicationSummary>;
  listUsers: (search: string, page: number) => Promise<UserPage>;
  listAdoptions: (status: string, page: number) => Promise<{ total: number; items: Adoption[] }>;
  reviews: (postId: string) => Promise<Review[]>;
  reviewAdoption: (post: Adoption, decision: string, feedback: string) => Promise<Adoption>;
  photoUrl: (path: string) => Promise<string>;
  listRescue: (kind: string, status: string, page: number) => Promise<{ total: number; items: RescueRecord[] }>;
  rescueDetail: (id: string, expensePage?: number) => Promise<RescueDetail>;
  saveNeedComments?: (record: Pick<RescueRecord, 'id' | 'version'>, comments: NeedCommentInput[], requestId: string) => Promise<NeedCommentResult>;
  reviewRescue: (record: RescueRecord, decision: RescueDecision) => Promise<RescueRecord>;
  reviewRescuerSeal?: (record: Pick<RescueRecord, 'id' | 'version'>, decision: string, note: string, reviewedProfile: boolean) => Promise<RescueRecord>;
  reviewInitialCasePacket?: (record: Pick<RescueRecord, 'id' | 'version'>, decision: InitialCaseDecision) => Promise<InitialCaseDecisionResult>;
  caseRevisionDetail?: (revisionId: string, expensePage?: number) => Promise<CaseRevisionPacket>;
  reviewCaseRevision?: (revision: Pick<CaseRevision, 'id' | 'version'>, decision: CaseRevisionDecision) => Promise<CaseRevisionDecisionResult>;
  saveCaseRevisionComments?: (revision: Pick<CaseRevision, 'id' | 'version'>, comments: NeedCommentInput[], requestId: string) => Promise<CaseRevisionCommentResult>;
  rescueFileUrl: (path: string) => Promise<string>;
  listContributions: (status: string, page: number) => Promise<{ total: number; items: Contribution[] }>;
  listReports?: (status: string, page: number) => Promise<{ total:number; items:ContentReport[] }>;
  resolveReport?: (id:string, status:string, resolution:string) => Promise<void>;
  listCaseUpdates?: (status:string, page:number) => Promise<{total:number;items:CaseUpdate[]}>;
  reviewCaseUpdate?: (update:CaseUpdate, decision:string, feedback:string) => Promise<CaseUpdate>;
  caseUpdatePhotoUrl?: (path:string) => Promise<string>;
  listRescuerProfiles?: (status:string, page:number) => Promise<{total:number;items:RescuerPublicProfile[]}>;
  reviewRescuerProfile?: (profile:RescuerPublicProfile, decision:string, feedback:string, fieldFeedback?:ProfileFieldFeedback) => Promise<RescuerPublicProfile>;
  profileAvatarUrl?: (path:string) => Promise<string>;
};

export function createAdminApi(client: SupabaseClient, environment: AdminEnvironment = 'test'): AdminApi {
  // A retained request can only be reconciled by the same authenticated actor.
  // This is local SDK state, not a new private record read. PostgreSQL still
  // rechecks membership and ownership on every initial decision and replay.
  const initialReviewActors=new Map<string,string>();
  const revisionActors=new Map<string,string>();
  async function bindRevisionActor(requestId:string) {
    const session=await client.auth.getSession();
    if(session.error)throw session.error;
    const actor=session.data.session?.user.id,previous=revisionActors.get(requestId);
    if(!actor||previous&&previous!==actor)throw {code:'42501'};
    revisionActors.set(requestId,actor);
  }
  const callbackKeys = ['code', 'flow_id', 'error', 'error_code', 'error_description', 'access_token', 'refresh_token', 'provider_token', 'provider_refresh_token'];
  const arrivedFromAuth = typeof window !== 'undefined' && (() => {
    const url = new URL(window.location.href);
    const fragment = new URLSearchParams(url.hash.slice(1));
    return callbackKeys.some(key => url.searchParams.has(key) || fragment.has(key));
  })();
  const pushNotifications = createAdminPushApi(client, import.meta.env.VITE_ADMIN_PUSH_PUBLIC_KEY);
  let callbackHandled = !arrivedFromAuth;
  let callbackSession: Promise<boolean> | undefined;
  function callbackFailure() { return Object.assign(new Error('Google sign-in failed'), { code: 'google_sign_in_failed' }); }
  async function restoreCallbackSession(): Promise<boolean> {
    // Share initialization across React/auth refreshes. The SDK consumes the PKCE
    // code before we remove callback parameters, including failed callback URLs.
    return callbackSession ??= (async () => {
      try {
        await client.auth.initialize();
        const { data, error } = await client.auth.getSession();
        return !error && !!data.session;
      } catch { return false; }
      finally {
        const savedQueue = takeOAuthQueue();
        const queue = queueFromUrl(window.location.href) ?? savedQueue;
        window.history.replaceState(window.history.state, '', adminQueueUrl(window.location.origin, queue));
      }
    })();
  }
  return {
    adoptionReport: createAdoptionReportReader(client),
    growth: createGrowthApi(client),
    environment,
    pushNotifications,
    storeCatalog: createStoreCatalogApi(client),
    videoModeration: createVideoModerationApi(client),
    listSupportRequests: supportRequests(client),
    async supportAttachmentUrl(path) { const {data,error}=await client.storage.from('dopmi-support-media').createSignedUrl(path,60); if(error) throw error; return data.signedUrl; },
    async listRescue(kind, status, page) { if(kind==='expense')throw {code:'22023',message:'Las necesidades se revisan dentro de su caso.'}; const {data,error}=await client.rpc('dopmi_admin_rescue',{kind_filter:kind,status_filter:status,page_number:page}); if(error) throw error; return data; },
    async rescueDetail(id, expensePage = 1) {
      const packet = await client.rpc('dopmi_admin_rescue_packet', { record_id: id, expense_page: expensePage });
      if (!packet.error) return packet.data;
      // Only an older deployment lacking the RPC may use the legacy detail.
      // Authorization and operational failures must never widen the read.
      if (!['PGRST202', '42883'].includes(packet.error.code)) throw packet.error;
      const { data, error } = await client.rpc('dopmi_rescue_detail', { record_id: id });
      if (error) throw error; return data;
    },
    async saveNeedComments(record, comments, requestId) {
      const { data, error } = await client.rpc('dopmi_comment_case_needs', { record_id: record.id, expected_version: record.version, comments, request_id: requestId });
      if (error) throw error; return data;
    },
    async reviewRescue(record, decision) {
      if(record.kind==='expense'||record.review_kind==='revision'||record.kind==='case'&&decision.decision==='approved')throw {code:'22023',message:'La aprobación requiere la revisión conjunta del caso.'};
      const {data,error}=await client.rpc('dopmi_review_rescue',{record_id:record.id,expected_version:record.version,...decision}); if(error) throw error; return data;
    },
    async reviewRescuerSeal(record, decision, note, reviewedProfile) {
      const { data, error } = await client.rpc('dopmi_review_rescuer_seal', {
        record_id: record.id, expected_version: record.version, decision, note, reviewed_profile: reviewedProfile,
      });
      if (error) throw error;
      return data;
    },
    async reviewInitialCasePacket(record, decision) {
      const session=await client.auth.getSession();
      if(session.error)throw session.error;
      const user=session.data.session?.user.id;
      const previous=initialReviewActors.get(decision.request_id);
      if(!user||previous&&previous!==user)throw {code:'42501'};
      initialReviewActors.set(decision.request_id,user);
      const {data,error}=await client.rpc('dopmi_review_initial_case_packet',{record_id:record.id,expected_version:record.version,...decision});
      if(error)throw error;return data;
    },
    async caseRevisionDetail(revisionId,expensePage=1) {
      const {data,error}=await client.rpc('dopmi_admin_case_revision_packet',{revision_id:revisionId,expense_page:expensePage});
      if(error)throw error;return data;
    },
    async reviewCaseRevision(revision,decision) {
      await bindRevisionActor(decision.request_id);
      const {data,error}=await client.rpc('dopmi_review_case_revision',{revision_id:revision.id,expected_version:revision.version,...decision});
      if(error)throw error;return data;
    },
    async saveCaseRevisionComments(revision,comments,requestId) {
      await bindRevisionActor(requestId);
      const {data,error}=await client.rpc('dopmi_comment_case_revision_needs',{revision_id:revision.id,expected_version:revision.version,comments,request_id:requestId});
      if(error)throw error;return data;
    },
    async rescueFileUrl(path) { const {data,error}=await client.storage.from('dopmi-rescue-evidence').createSignedUrl(path,60); if(error) throw error; return data.signedUrl; },
    async listContributions(status, page) { const {data,error}=await client.rpc('dopmi_admin_donations',{status_filter:status,page_number:page}); if(error) throw error; if (!data || !Array.isArray(data.items) || typeof data.total !== 'number') throw new Error('invalid_response'); return data; },
    ...createReportModerationApi(client),
    async listReports(status,page) { const {data,error}=await client.rpc('dopmi_admin_reports',{status_filter:status,page_number:page}); if(error) throw error; return data; },
    async resolveReport(id,status,resolution) { const {error}=await client.rpc('dopmi_admin_resolve_report',{report_id:id,next_status:status,resolution_note:resolution}); if(error) throw error; },
    async listCaseUpdates(status,page) { const {data,error}=await client.rpc('dopmi_admin_case_updates',{status_filter:status,page_number:page}); if(error) throw error; return data; },
    async reviewCaseUpdate(update,decision,feedback) { const {data,error}=await client.rpc('dopmi_review_case_update',{update_id:update.id,expected_version:update.version,decision,feedback}); if(error) throw error; return data; },
    async caseUpdatePhotoUrl(path) { const {data,error}=await client.storage.from('dopmi-case-update-media').createSignedUrl(path,60); if(error) throw error; return data.signedUrl; },
    async listRescuerProfiles(status,page) { const {data,error}=await client.rpc('dopmi_admin_rescuer_profiles',{status_filter:status,page_number:page}); if(error) throw error; return data; },
    async reviewRescuerProfile(profile,decision,feedback,fieldFeedback = {}) { validateProfileFieldFeedback(fieldFeedback); const {data,error}=await client.rpc('dopmi_review_rescuer_profile_v2',{profile_owner:profile.owner_id,expected_version:profile.version,decision,feedback,field_feedback:fieldFeedback}); if(error) throw error; return data; },
    async profileAvatarUrl(path) { const {data,error}=await client.storage.from('dopmi-rescuer-profile-media').createSignedUrl(path,60); if(error) throw error; return data.signedUrl; },
    async session() {
      if (!callbackHandled) {
        if (!await restoreCallbackSession()) throw callbackFailure();
        callbackHandled = true;
        return true;
      }
      const { data, error } = await client.auth.getSession(); if (error) throw error; return !!data.session;
    },
    watch(onChange) {
      let active = true;
      let previous: { user: string; token: string } | null = null;
      const { data } = client.auth.onAuthStateChange((event, session) => {
        if (!active) return;
        const user = session?.user?.id, token = session?.access_token;
        const current = event !== 'SIGNED_OUT' && typeof user === 'string' && user.length > 0 &&
          typeof token === 'string' && token.length > 0 ? { user, token } : null;
        // The SDK can confirm the identical session when returning from a PDF.
        // Only that duplicate is redundant; token/account changes and every
        // other event still recheck server access and clear private views.
        const duplicate = event === 'SIGNED_IN' && current !== null && previous !== null &&
          current.user === previous.user && current.token === previous.token;
        previous = current;
        if (!duplicate) onChange();
      });
      return () => { active = false; previous = null; data.subscription.unsubscribe(); };
    },
    async login(email, password) { callbackHandled = true; const { error } = await client.auth.signInWithPassword({ email, password }); if (error) throw error; },
    loginWithGoogle: environment === 'production' ? async () => {
      callbackHandled = true;
      storeOAuthQueue(queueFromUrl(window.location.href));
      try {
        const { error } = await client.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: new URL('/', window.location.origin).href } });
        if (error) throw callbackFailure();
      } catch {
        storeOAuthQueue(null);
        throw callbackFailure();
      }
    } : undefined,
    async logout() {
      callbackHandled = true;
      storeOAuthQueue(null);
      if (pushNotifications) await revokeAdminPushOnLogout(pushNotifications);
      const { error } = await client.auth.signOut({ scope: 'local' });
      if (error) throw error;
    },
    async isAdmin() { const { data, error } = await client.rpc('dopmi_is_admin'); if (error) throw error; return data === true; },
    async firstPublicationSummary() {
      const { data, error } = await client.rpc('dopmi_admin_first_publication');
      if (error) throw error;
      return data;
    },
    async listUsers(search, page) {
      const { data, error } = await client.rpc('admin_list_users', { search_text: search, page_number: page, page_size: 20 });
      if (error) throw error;
      if (!data || !Array.isArray(data.users) || typeof data.total !== 'number') throw new Error('invalid_response');
      return data as UserPage;
    },
    async listAdoptions(status, page) {
      const { data, error } = await client.rpc('dopmi_admin_adoptions', { status_filter: status, page_number: page });
      if (error) throw error; return data;
    },
    async reviews(postId) {
      const { data, error } = await client.rpc('dopmi_adoption_reviews', { post_id: postId });
      if (error) throw error; return data;
    },
    async reviewAdoption(post, decision, feedback) {
      const { data, error } = await client.rpc('dopmi_review_adoption', { post_id: post.id, expected_version: post.version, decision, feedback });
      if (error) throw error; return data;
    },
    async photoUrl(path) {
      const { data, error } = await client.storage.from('dopmi-adoption-photos').createSignedUrl(path, 60);
      if (error) throw error; return data.signedUrl;
    },
  };
}

export function configuredApi(): AdminApi | null {
  const url = import.meta.env.VITE_SUPABASE_URL;
  const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY;
  const environment = import.meta.env.VITE_DOPMI_ENVIRONMENT ?? 'test';
  if (!url || !key) return null;
  try {
    if (environment !== 'test' && environment !== 'production') return null;
    const parsed = new URL(url);
    if (parsed.username || parsed.password || parsed.search || parsed.hash || parsed.pathname !== '/') return null;
    const local = ['localhost', '127.0.0.1'].includes(parsed.hostname);
    const project = environment === 'production' ? 'ysaoeuidcvgtlmphmeyb' : 'ohqxranynackjignryep';
    if (local) {
      if (environment !== 'test' || !['http:', 'https:'].includes(parsed.protocol)) return null;
    } else if (parsed.protocol !== 'https:' || parsed.hostname !== `${project}.supabase.co` || parsed.port) return null;
    // Only public client credentials reach the frontend. An opaque publishable
    // key's project binding still requires the deployment's operational check.
    if (!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) {
      const parts = key.split('.');
      if (parts.length !== 3 || parts.some((part: string) => !/^[A-Za-z0-9_-]+$/.test(part))) return null;
      const payload = JSON.parse(atob(parts[1].replace(/-/g, '+').replace(/_/g, '/')));
      if (payload.role !== 'anon' || (local ? payload.ref != null : payload.ref !== project)) return null;
    }
    return createAdminApi(createClient(parsed.origin, key, { auth: { flowType: 'pkce', detectSessionInUrl: true } }), environment);
  } catch { return null; }
}

export function errorMessage(error: unknown): string {
  const code = typeof error === 'object' && error !== null && 'code' in error ? String(error.code) : '';
  if (code === 'profile_field_feedback_limit') return 'Reduce los comentarios por campo a un total de 5000 caracteres.';
  if (code === 'invalid_credentials') return 'Revisa tu correo y contraseña.';
  if (code === 'email_not_confirmed') return 'Confirma tu correo antes de iniciar sesión.';
  if (code === 'google_sign_in_failed') return 'No pudimos completar el acceso con Google. Puedes intentarlo de nuevo o usar tu correo y contraseña.';
  if (code === '42501') return 'Tu cuenta no tiene acceso administrativo. Vuelve a iniciar sesión o contacta al responsable.';
  if (code === '40001') return 'La publicación cambió. Cierra el detalle y actualiza la lista antes de revisarla otra vez.';
  if (code === '22023') return 'La decisión no está disponible. Revisa el estado y escribe un motivo de 5 a 2000 caracteres.';
  if (code === 'over_request_rate_limit' || code === 'over_email_send_rate_limit') return 'Espera un momento antes de intentarlo otra vez.';
  return 'No pudimos completar la solicitud. Comprueba tu conexión e inténtalo de nuevo.';
}
