import { DEFAULT_SETTINGS } from '../db/migrate';
import { query, queryOne } from '../db/pool';

export type MaintenanceSettings = { enabled: boolean; message: string };
export type AppUpdateSettings = {
  latestVersion: string;
  minVersion: string;
  force: boolean;
  message: string;
  url: string;
};
export type SupportSettings = { whatsapp: string };
export type RefreshSettings = { token: number };
export type ChannelAccessSettings = { allFree: boolean };
export type AppModeSettings = { wallpaperOnly: boolean };
export type OfferType = 'discount' | 'free';
export type OfferSettings = {
  id: string;
  enabled: boolean;
  type: OfferType;
  title: string;
  subtitle: string;
  discountPercent: number;
  discountTzs: number;
  planId: string;
  freeDays: number;
  endsAt: string;
};

type SettingsMap = {
  maintenance: MaintenanceSettings;
  app_update: AppUpdateSettings;
  support: SupportSettings;
  refresh: RefreshSettings;
  channel_access: ChannelAccessSettings;
  app_mode: AppModeSettings;
  offer: OfferSettings;
};

export async function getSetting<K extends keyof SettingsMap>(key: K): Promise<SettingsMap[K]> {
  const row = await queryOne<{ value: SettingsMap[K] }>(
    'SELECT value FROM settings WHERE key = $1',
    [key],
  );
  return { ...(DEFAULT_SETTINGS[key] as SettingsMap[K]), ...(row?.value ?? {}) };
}

export async function setSetting<K extends keyof SettingsMap>(
  key: K,
  value: SettingsMap[K],
): Promise<SettingsMap[K]> {
  await query(
    `INSERT INTO settings (key, value, updated_at) VALUES ($1, $2, now())
     ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now()`,
    [key, JSON.stringify(value)],
  );
  return value;
}

/** Changing the token makes every user app restart and reload its data. */
export async function bumpRefreshToken(): Promise<number> {
  const token = Date.now();
  await setSetting('refresh', { token });
  return token;
}

function compareVersions(a: string, b: string): number {
  const x = a.split('.').map((p) => Number.parseInt(p, 10) || 0);
  const y = b.split('.').map((p) => Number.parseInt(p, 10) || 0);
  for (let i = 0; i < 3; i++) {
    const d = (x[i] ?? 0) - (y[i] ?? 0);
    if (d !== 0) return Math.sign(d);
  }
  return 0;
}

export function isOfferActive(offer: OfferSettings | null | undefined, now = Date.now()): boolean {
  if (!offer || !offer.enabled || !offer.endsAt) return false;
  const endsMs = Date.parse(offer.endsAt);
  if (!Number.isFinite(endsMs) || endsMs <= now) return false;
  if (offer.type === 'free') return offer.freeDays >= 1;
  return offer.discountPercent > 0 || offer.discountTzs > 0;
}

export type PlanPricing = {
  priceTzs: number;
  originalPriceTzs: number | null;
  offerBadge: string;
};

/** Computes a package's effective price under the currently active offer. */
export function effectivePlanPrice(
  plan: { id: string; price_tzs: number },
  offer: OfferSettings | null | undefined,
  now = Date.now(),
): PlanPricing {
  const base = Math.max(0, Math.round(plan.price_tzs));
  if (!offer || !isOfferActive(offer, now) || offer.type !== 'discount') {
    return { priceTzs: base, originalPriceTzs: null, offerBadge: '' };
  }
  if (offer.planId && offer.planId !== plan.id) {
    return { priceTzs: base, originalPriceTzs: null, offerBadge: '' };
  }
  if (offer.discountPercent > 0) {
    const pct = Math.min(95, Math.max(1, Math.round(offer.discountPercent)));
    const raw = (base * (100 - pct)) / 100;
    const rounded = base >= 500 ? Math.round(raw / 50) * 50 : Math.round(raw);
    const priceTzs = Math.min(base, Math.max(100, rounded));
    if (priceTzs < base) {
      return { priceTzs, originalPriceTzs: base, offerBadge: `-${pct}%` };
    }
  }
  if (offer.discountTzs > 0) {
    const off = Math.round(offer.discountTzs);
    const priceTzs = Math.max(100, base - off);
    if (priceTzs < base) {
      const saved = base - priceTzs;
      return {
        priceTzs,
        originalPriceTzs: base,
        offerBadge: `-TSh ${saved.toLocaleString('en-US')}`,
      };
    }
  }
  return { priceTzs: base, originalPriceTzs: null, offerBadge: '' };
}

export async function getAppConfig() {
  const [maintenance, update, support, refresh, channelAccess, appMode, offer] = await Promise.all([
    getSetting('maintenance'),
    getSetting('app_update'),
    getSetting('support'),
    getSetting('refresh'),
    getSetting('channel_access'),
    getSetting('app_mode'),
    getSetting('offer'),
  ]);
  // Apps block below minVersion, so "must update" has to cover everything
  // older than the latest release, including apps already installed.
  const minVersion =
    update.force && compareVersions(update.latestVersion, update.minVersion) > 0
      ? update.latestVersion
      : update.minVersion;
  const activeOffer = !channelAccess.allFree && !appMode.wallpaperOnly && isOfferActive(offer);
  return {
    maintenance,
    update: { ...update, minVersion },
    supportWhatsApp: support.whatsapp,
    refreshToken: refresh.token,
    allChannelsFree: channelAccess.allFree,
    wallpaperMode: appMode.wallpaperOnly,
    offer: activeOffer ? { ...offer, active: true } : null,
  };
}
