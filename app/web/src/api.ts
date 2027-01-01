export interface ApiSnapshot {
  version: { version: string; commit: string; environment: string };
  status: { status: 'ok' | 'degraded'; uptimeSeconds: number; secret: { configured: boolean; revision: string | null } };
}

async function getJson<T>(path: string, signal: AbortSignal): Promise<T> {
  const response = await fetch(path, { signal, headers: { accept: 'application/json' } });
  if (!response.ok) throw new Error(`API answered ${response.status}`);
  return (await response.json()) as T;
}

/** Both calls share one deadline, so a hanging API shows up as "unavailable" and not as a stale page. */
export async function fetchSnapshot(signal: AbortSignal, timeoutMs = 3_000): Promise<ApiSnapshot> {
  const deadline = AbortSignal.any([signal, AbortSignal.timeout(timeoutMs)]);
  const [version, status] = await Promise.all([
    getJson<ApiSnapshot['version']>('/api/version', deadline),
    getJson<ApiSnapshot['status']>('/api/status', deadline),
  ]);
  return { version, status };
}
