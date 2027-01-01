import { z } from 'zod';

const flag = z.enum(['true', 'false']).default('false').transform((value) => value === 'true');

const schema = z
  .object({
    APP_ENV: z.enum(['local', 'dev', 'prod']).default('local'),
    APP_VERSION: z.string().min(1).default('0.0.0-dev'),
    APP_COMMIT: z.string().min(1).default('unknown'),
    PORT: z.coerce.number().int().min(0).max(65535).default(8080),
    MANAGEMENT_PORT: z.coerce.number().int().min(0).max(65535).default(9464),
    LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent']).default('info'),
    // Time between "not ready" and closing the listener, so that load balancers stop sending first.
    SHUTDOWN_DELAY_MS: z.coerce.number().int().min(0).max(60_000).default(5_000),
    SHUTDOWN_TIMEOUT_MS: z.coerce.number().int().min(100).max(120_000).default(15_000),
    SECRET_DIR: z.string().min(1).optional(),
    FAULT_INJECTION_ENABLED: flag,
    FAULT_ERROR_RATE: z.coerce.number().min(0).max(1).default(0),
    FAULT_LATENCY_MS: z.coerce.number().int().min(0).max(30_000).default(0),
  })
  .superRefine((env, ctx) => {
    if (env.APP_ENV === 'prod' && env.FAULT_INJECTION_ENABLED) {
      ctx.addIssue({
        code: 'custom',
        path: ['FAULT_INJECTION_ENABLED'],
        message: 'fault injection must not be enabled in prod',
      });
    }
    if (!env.FAULT_INJECTION_ENABLED && (env.FAULT_ERROR_RATE > 0 || env.FAULT_LATENCY_MS > 0)) {
      ctx.addIssue({
        code: 'custom',
        path: ['FAULT_INJECTION_ENABLED'],
        message: 'FAULT_ERROR_RATE and FAULT_LATENCY_MS need FAULT_INJECTION_ENABLED=true',
      });
    }
  });

export type Config = z.infer<typeof schema>;

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const result = schema.safeParse(env);
  if (!result.success) {
    throw new Error(`Invalid configuration:\n${z.prettifyError(result.error)}`);
  }
  return result.data;
}
