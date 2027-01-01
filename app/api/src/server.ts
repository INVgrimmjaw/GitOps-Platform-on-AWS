import { stopTracing } from './otel.js'; // keep first: patches http and express
import { pino } from 'pino';
import { createApp, createManagementApp, type Lifecycle } from './app.js';
import { loadConfig } from './config.js';
import { createMetrics } from './metrics.js';
import { shutdown } from './shutdown.js';

const config = loadConfig();
const logger = pino({
  level: config.LOG_LEVEL,
  base: { service: 'sample-api', version: config.APP_VERSION, env: config.APP_ENV },
  formatters: { level: (label) => ({ level: label }) },
  timestamp: pino.stdTimeFunctions.isoTime,
});

const metrics = createMetrics(config);
const lifecycle: Lifecycle = { ready: false };

const managementServer = createManagementApp(metrics, lifecycle).listen(config.MANAGEMENT_PORT, onListen('management'));
const publicServer = createApp({ config, logger, metrics }).listen(config.PORT, (err) => {
  onListen('public')(err);
  lifecycle.ready = true;
});

function onListen(name: string) {
  return (err?: Error) => {
    if (err) {
      logger.fatal({ err, listener: name }, 'could not listen');
      process.exit(1);
    }
    logger.info({ listener: name, port: name === 'public' ? config.PORT : config.MANAGEMENT_PORT }, 'listening');
  };
}

if (config.FAULT_INJECTION_ENABLED) {
  logger.warn(
    { errorRate: config.FAULT_ERROR_RATE, latencyMs: config.FAULT_LATENCY_MS },
    'fault injection is enabled',
  );
}

let stopping = false;
for (const signal of ['SIGTERM', 'SIGINT'] as const) {
  process.on(signal, () => {
    if (stopping) return;
    stopping = true;
    shutdown({
      publicServer,
      managementServer,
      lifecycle,
      logger,
      delayMs: config.SHUTDOWN_DELAY_MS,
      timeoutMs: config.SHUTDOWN_TIMEOUT_MS,
    }).then(
      async (drained) => {
        await stopTracing();
        process.exit(drained ? 0 : 1);
      },
      (err: unknown) => {
        logger.fatal({ err }, 'shutdown failed');
        process.exit(1);
      },
    );
  });
}
