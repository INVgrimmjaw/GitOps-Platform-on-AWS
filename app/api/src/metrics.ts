import type { Request, RequestHandler } from 'express';
import { Counter, Gauge, Histogram, Registry, collectDefaultMetrics } from '@prometheus-io/client';
import type { Config } from './config.js';

export interface Metrics {
  registry: Registry;
  middleware: RequestHandler;
}

/** The matched route pattern, never the raw path: raw paths would create unlimited label values. */
function routeLabel(req: Request): string {
  const route: unknown = req.route?.path;
  return typeof route === 'string' ? `${req.baseUrl}${route}` : 'unmatched';
}

export function createMetrics(config: Config): Metrics {
  const registry = new Registry();
  collectDefaultMetrics({ register: registry });

  new Gauge({
    name: 'app_build_info',
    help: 'Running version, always 1',
    labelNames: ['version', 'commit'],
    registers: [registry],
  }).set({ version: config.APP_VERSION, commit: config.APP_COMMIT }, 1);

  const duration = new Histogram({
    name: 'http_request_duration_seconds',
    help: 'Duration of API requests',
    labelNames: ['method', 'route', 'status_code'],
    // 0.2 is the latency objective, so it must be a bucket boundary.
    buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.15, 0.2, 0.3, 0.5, 1, 2.5, 5, 10],
    registers: [registry],
  });

  const aborted = new Counter({
    name: 'http_requests_aborted_total',
    help: 'Requests the client closed before the response was sent',
    registers: [registry],
  });

  const middleware: RequestHandler = (req, res, next) => {
    const stop = duration.startTimer();
    res.once('close', () => {
      if (!res.writableFinished) {
        aborted.inc();
        return;
      }
      stop({ method: req.method, route: routeLabel(req), status_code: res.statusCode });
    });
    next();
  };

  return { registry, middleware };
}
