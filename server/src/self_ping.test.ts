import { describe, expect, test } from 'bun:test';
import { pingOnce, selfPingUrl, startSelfPing } from './self_ping';

describe('self ping', () => {
  test('no url means no ping', () => {
    expect(selfPingUrl({})).toBeNull();
    expect(startSelfPing({}, async () => new Response('x'))).toBeNull();
  });

  test('uses the Render address and can be turned off', () => {
    expect(selfPingUrl({ RENDER_EXTERNAL_URL: 'https://x.onrender.com/' })).toBe('https://x.onrender.com/ping');
    expect(selfPingUrl({ SELF_PING_URL: 'https://y.example', RENDER_EXTERNAL_URL: 'https://x.onrender.com' })).toBe('https://y.example/ping');
    expect(selfPingUrl({ RENDER_EXTERNAL_URL: 'https://x.onrender.com', SELF_PING: 'off' })).toBeNull();
  });

  test('pings on the interval and survives errors', async () => {
    const seen: string[] = [];
    let n = 0;
    const timer = startSelfPing({ RENDER_EXTERNAL_URL: 'https://x.onrender.com' }, async (url) => {
      seen.push(url);
      n += 1;
      if (n === 1) throw new Error('down');
      return new Response('pong');
    }, 20);
    await new Promise((r) => setTimeout(r, 75));
    clearInterval(timer!);
    expect(seen.length).toBeGreaterThanOrEqual(2);
    expect(seen[0]).toBe('https://x.onrender.com/ping');
    expect(await pingOnce('https://x', async () => new Response('no', { status: 500 }))).toBe(false);
  });
});
