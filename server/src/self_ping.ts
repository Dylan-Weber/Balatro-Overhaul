export const SELF_PING_MS = 10 * 60 * 1000;

type Fetcher = (url: string, init?: RequestInit) => Promise<Response>;

export function selfPingUrl(env: Record<string, string | undefined> = process.env): string | null {
  const base = (env.SELF_PING_URL ?? env.RENDER_EXTERNAL_URL ?? '').trim().replace(/\/+$/, '');
  if (!base || env.SELF_PING === 'off') return null;
  return `${base}/ping`;
}

export async function pingOnce(url: string, fetcher: Fetcher = fetch): Promise<boolean> {
  try {
    const res = await fetcher(url, { signal: AbortSignal.timeout(15000), headers: { 'User-Agent': 'overhaul-self-ping' } });
    return res.ok;
  } catch {
    return false;
  }
}

export function startSelfPing(env: Record<string, string | undefined> = process.env, fetcher: Fetcher = fetch, every = SELF_PING_MS): ReturnType<typeof setInterval> | null {
  const url = selfPingUrl(env);
  if (!url) return null;
  const timer = setInterval(() => { void pingOnce(url, fetcher); }, every);
  if (typeof timer === 'object' && timer && 'unref' in timer) (timer as { unref: () => void }).unref();
  return timer;
}
