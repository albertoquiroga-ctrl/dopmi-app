
import type { SupabaseClient } from '@supabase/supabase-js';

export type GrowthPlacement = {
  token: string;
  is_qa?: boolean;
  network: string;
  channel: string;
  audience: string;
  post_type: string;
  proposition: string;
  tone: string;
  cta: string;
  copy_version: string;
  campaign: string;
  experiment: string;
  experiment_id: string;
  apple_campaign: string;
  variant: string;
  status: string;
  contacted_at: string | null;
  social_reply_at: string | null;
  mature: boolean;
  traffic: { android: number; ios: number; ios_requests: number; previews: number };
  outcomes: {
    retained_sources: number; first_submissions: number; first_approvals: number;
    extra_submissions: number; first_messages: number; first_messages_mature_72h: number;
    own_replies: number; received_replies_72h: number; bilateral_conversations: number; adopter_replies: number;
  } | null;
};

export type StoreGrowthRow = {
  mode: string; surface: string; platform: string; category: string | null;
  product: string | null; asin: string | null; stage: string; events: number; visits: number;
};
export type StoreGrowthFunnel = {
  mode: string; surface: string; platform: string; catalog_visits: number; visits_with_accepted: number;
  visits_with_empty: number; empty_visits_with_product: number;
};
export type GrowthCut = {
  provider: string; platform: string; campaign: string; metric: string;
  period_start: string; period_end: string; amount: number; evidence_ref: string;
};
export type GrowthReport = {
  as_of: string; traffic_observed_from: string | null; placements: GrowthPlacement[]; store: StoreGrowthRow[];
  store_funnels: StoreGrowthFunnel[]; provider_cuts: GrowthCut[];
};
export type GrowthPlacementInput = Omit<GrowthPlacement,
  'token' | 'experiment_id' | 'apple_campaign' | 'mature' | 'traffic' | 'outcomes'>;

export function createGrowthApi(client: SupabaseClient) {
  return {
    async report(from: string, to: string): Promise<GrowthReport> {
      const { data, error } = await client.rpc('dopmi_admin_growth_report', { p_from: from, p_to: to });
      if (error) throw error;
      return data;
    },
    async savePlacement(token: string | null, requestId: string, fields: GrowthPlacementInput): Promise<string> {
      const { data, error } = await client.rpc('dopmi_admin_save_growth_placement', {
        p_token: token, p_request_id: requestId, p_fields: fields,
      });
      if (error) throw error;
      return data;
    },
    async saveCut(cut: GrowthCut): Promise<void> {
      const { error } = await client.rpc('dopmi_admin_save_growth_cut', {
        p_provider: cut.provider, p_platform: cut.platform, p_campaign: cut.campaign, p_metric: cut.metric,
        p_from: cut.period_start, p_to: cut.period_end, p_amount: cut.amount, p_evidence: cut.evidence_ref,
      });
      if (error) throw error;
    },
  };
}
export type GrowthApi = ReturnType<typeof createGrowthApi>;

export function rate(numerator: number, denominator: number) {
  return denominator > 0 ? 100 * numerator / denominator : null;
}
