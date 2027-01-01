import { setTimeout as sleep } from 'node:timers/promises';
import type { RequestHandler } from 'express';
import { z } from 'zod';
import type { Config } from './config.js';

/**
 * Faults for tests, in two forms:
 *  - per release: FAULT_ERROR_RATE / FAULT_LATENCY_MS make a whole version bad (canary tests)
 *  - per request: the x-fault-inject header makes one request bad (alert tests)
 * Both are ignored unless FAULT_INJECTION_ENABLED=true, which the config refuses in prod.
 */
const headerSchema = z
  .string()
  .regex(/^(error|latency=\d{1,5})$/)
  .transform((value) =>
    value === 'error'
      ? { error: true, latencyMs: 0 }
      : { error: false, latencyMs: Math.min(Number(value.slice('latency='.length)), 30_000) },
  );

export class InjectedFaultError extends Error {
  override name = 'InjectedFaultError';
}

export function faultInjection(config: Config, random: () => number = Math.random): RequestHandler {
  if (!config.FAULT_INJECTION_ENABLED) {
    return (_req, _res, next) => next();
  }
  return async (req, _res, next) => {
    const parsed = headerSchema.safeParse(req.get('x-fault-inject'));
    const fromHeader = parsed.success ? parsed.data : { error: false, latencyMs: 0 };

    const latencyMs = Math.max(config.FAULT_LATENCY_MS, fromHeader.latencyMs);
    if (latencyMs > 0) await sleep(latencyMs);

    if (fromHeader.error || random() < config.FAULT_ERROR_RATE) {
      throw new InjectedFaultError('injected fault');
    }
    next();
  };
}
