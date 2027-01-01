import { randomUUID } from 'node:crypto';
import { trace } from '@opentelemetry/api';
import express, { type ErrorRequestHandler, type Express } from 'express';
import helmet from 'helmet';
import type { Logger } from 'pino';
import { pinoHttp } from 'pino-http';
import { z } from 'zod';
import type { Config } from './config.js';
import { InjectedFaultError, faultInjection } from './faults.js';
import type { Metrics } from './metrics.js';
import { readSecretStatus } from './secret.js';

export interface Lifecycle {
  ready: boolean;
}

interface Dependencies {
  config: Config;
  logger: Logger;
  metrics: Metrics;
  random?: () => number;
}

const echoQuery = z.object({ message: z.string().trim().min(1).max(200) });
const requestIdPattern = /^[A-Za-z0-9_-]{1,64}$/;

/** Public application: everything the Gateway can reach. */
export function createApp({ config, logger, metrics, random }: Dependencies): Express {
  const app = express();
  app.use(helmet());
  app.use(
    pinoHttp({
      logger,
      genReqId: (req, res) => {
        const incoming = req.headers['x-request-id'];
        const id = typeof incoming === 'string' && requestIdPattern.test(incoming) ? incoming : randomUUID();
        res.setHeader('x-request-id', id);
        return id;
      },
      customProps: () => {
        const traceId = trace.getActiveSpan()?.spanContext().traceId;
        return traceId ? { trace_id: traceId } : {};
      },
      customLogLevel: (_req, res, err) => {
        if (err || res.statusCode >= 500) return 'error';
        return res.statusCode >= 400 ? 'warn' : 'info';
      },
      // Headers are left out on purpose: they can carry credentials.
      serializers: {
        req: (req: { id: unknown; method: string; url: string }) => ({
          id: req.id,
          method: req.method,
          path: req.url.split('?')[0],
        }),
        res: (res: { statusCode: number }) => ({ statusCode: res.statusCode }),
      },
    }),
  );
  app.use(metrics.middleware);

  const api = express.Router();
  api.use(faultInjection(config, random));

  api.get('/version', (_req, res) => {
    res.json({
      name: 'sample-api',
      version: config.APP_VERSION,
      commit: config.APP_COMMIT,
      environment: config.APP_ENV,
    });
  });

  api.get('/status', async (_req, res) => {
    const secret = await readSecretStatus(config.SECRET_DIR);
    res.json({
      status: secret.configured && !secret.loaded ? 'degraded' : 'ok',
      uptimeSeconds: Math.round(process.uptime()),
      secret,
    });
  });

  api.get('/echo', (req, res) => {
    const query = echoQuery.safeParse(req.query);
    if (!query.success) {
      res.status(400).json({ error: 'invalid_request', issues: z.flattenError(query.error).fieldErrors });
      return;
    }
    res.json(query.data);
  });

  app.use('/api', api);
  app.use((_req, res) => {
    res.status(404).json({ error: 'not_found' });
  });

  const onError: ErrorRequestHandler = (err, req, res, next) => {
    if (res.headersSent) {
      next(err);
      return;
    }
    req.log.error({ err }, 'request failed');
    res.status(500).json({ error: err instanceof InjectedFaultError ? 'injected_fault' : 'internal_error' });
  };
  app.use(onError);
  return app;
}

/** Management application: probes and metrics, on a port that the Gateway does not route to. */
export function createManagementApp(metrics: Metrics, lifecycle: Lifecycle): Express {
  const app = express();
  app.disable('x-powered-by');
  app.get('/healthz', (_req, res) => {
    res.json({ status: 'alive' });
  });
  app.get('/readyz', (_req, res) => {
    res.status(lifecycle.ready ? 200 : 503).json({ ready: lifecycle.ready });
  });
  app.get('/metrics', async (_req, res) => {
    res.type(metrics.registry.contentType).send(await metrics.registry.metrics());
  });
  return app;
}
