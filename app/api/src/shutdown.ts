import type { Server } from 'node:http';
import { setTimeout as sleep } from 'node:timers/promises';
import type { Logger } from 'pino';
import type { Lifecycle } from './app.js';

interface ShutdownOptions {
  publicServer: Server;
  managementServer: Server;
  lifecycle: Lifecycle;
  logger: Logger;
  delayMs: number;
  timeoutMs: number;
}

/**
 * server.close() waits for every connection. A keep-alive connection that finishes its last request
 * during the drain would stay open until its idle timeout, so idle ones are closed repeatedly.
 */
async function close(server: Server): Promise<void> {
  const sweep = setInterval(() => server.closeIdleConnections(), 50);
  try {
    await new Promise<void>((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  } finally {
    clearInterval(sweep);
  }
}

/**
 * 1. report "not ready" so that no new traffic is routed here
 * 2. keep serving while that news spreads
 * 3. stop accepting connections and let running requests finish, up to the timeout
 * Returns true if every request finished in time.
 */
export async function shutdown(options: ShutdownOptions): Promise<boolean> {
  const { publicServer, managementServer, lifecycle, logger, delayMs, timeoutMs } = options;
  lifecycle.ready = false;
  logger.info({ delayMs }, 'shutdown started, draining');
  await sleep(delayMs);

  const deadline = new AbortController();
  const drained = await Promise.race([
    close(publicServer).then(() => true),
    sleep(timeoutMs, false, { signal: deadline.signal }).catch(() => false),
  ]);
  deadline.abort();
  if (!drained) {
    logger.warn({ timeoutMs }, 'shutdown timeout reached, closing open connections');
    publicServer.closeAllConnections();
  }
  managementServer.closeAllConnections();
  await close(managementServer);
  logger.info({ drained }, 'shutdown complete');
  return drained;
}
