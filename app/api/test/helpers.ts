import { pino } from 'pino';
import { createApp, createManagementApp, type Lifecycle } from '../src/app.js';
import { loadConfig } from '../src/config.js';
import { createMetrics } from '../src/metrics.js';

export const silent = pino({ level: 'silent' });

export function build(env: NodeJS.ProcessEnv = {}, random?: () => number) {
  const config = loadConfig({ APP_VERSION: '1.2.3', APP_COMMIT: 'abc1234', ...env });
  const metrics = createMetrics(config);
  const lifecycle: Lifecycle = { ready: true };
  return {
    config,
    lifecycle,
    metrics,
    app: createApp({ config, logger: silent, metrics, ...(random ? { random } : {}) }),
    management: createManagementApp(metrics, lifecycle),
  };
}
