import { once } from 'node:events';
import type { AddressInfo } from 'node:net';
import { describe, expect, it } from 'vitest';
import { shutdown } from '../src/shutdown.js';
import { build, silent } from './helpers.js';

async function start() {
  const built = build({ FAULT_INJECTION_ENABLED: 'true' });
  const publicServer = built.app.listen(0, '127.0.0.1');
  const managementServer = built.management.listen(0, '127.0.0.1');
  await Promise.all([once(publicServer, 'listening'), once(managementServer, 'listening')]);
  const url = (server: typeof publicServer) => `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  return {
    ...built,
    publicServer,
    managementServer,
    api: `${url(publicServer)}/api/version`,
    ready: `${url(managementServer)}/readyz`,
  };
}

describe('graceful shutdown', () => {
  it('turns unready first, keeps serving, then finishes running requests', async () => {
    const s = await start();
    const slow = fetch(s.api, { headers: { 'x-fault-inject': 'latency=1500' } });
    await new Promise((resolve) => setTimeout(resolve, 50));
    const done = shutdown({ ...s, logger: silent, delayMs: 1_000, timeoutMs: 4_000 });

    expect((await fetch(s.ready)).status).toBe(503);
    expect((await fetch(s.api)).status).toBe(200);
    expect((await slow).status).toBe(200);
    // False here would mean that an idle keep-alive connection held the process open.
    await expect(done).resolves.toBe(true);
    await expect(fetch(s.api)).rejects.toThrow();
  });

  it('gives up on requests that outlive the timeout', async () => {
    const s = await start();
    const stuck = fetch(s.api, { headers: { 'x-fault-inject': 'latency=5000' } }).then(
      () => 'answered',
      () => 'cut off',
    );
    await new Promise((resolve) => setTimeout(resolve, 50));
    await expect(shutdown({ ...s, logger: silent, delayMs: 0, timeoutMs: 100 })).resolves.toBe(false);
    await expect(stuck).resolves.toBe('cut off');
  });
});
