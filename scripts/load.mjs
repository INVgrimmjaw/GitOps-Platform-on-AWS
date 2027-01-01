#!/usr/bin/env node
// Sends steady traffic through the Gateway and reports what the clients saw.
//
//   node scripts/load.mjs [--rps 20] [--duration 60] [--fault error|latency=800] [--fault-ratio 0.2]
//                         [--host sample.localhost] [--port 8088] [--apps api,web]
//
// With "--apps api,web", each app gets half of the requests. Use it when both are released: a canary
// without traffic cannot be judged and waits for a person.
import http from 'node:http';
import { setTimeout as sleep } from 'node:timers/promises';
import { parseArgs } from 'node:util';

const { values } = parseArgs({
  options: {
    rps: { type: 'string', default: '20' },
    duration: { type: 'string', default: '60' },
    fault: { type: 'string' },
    'fault-ratio': { type: 'string', default: '1' },
    host: { type: 'string', default: 'sample.localhost' },
    port: { type: 'string', default: '8088' },
    apps: { type: 'string', default: 'api' },
  },
});
const number = (name) => {
  const value = Number(values[name]);
  if (!Number.isFinite(value) || value < 0) throw new Error(`--${name} must be a number`);
  return value;
};
const rps = number('rps');
const total = Math.round(rps * number('duration'));
const ratio = number('fault-ratio');
const paths = values.apps.split(',').map((app) => {
  const path = { api: '/api/version', web: '/' }[app];
  if (!path) throw new Error(`unknown app: ${app}`);
  return path;
});

const agent = new http.Agent({ keepAlive: true, maxSockets: 100 });
const seen = { requests: 0, statuses: {}, versions: {} };
const latencies = [];
const add = (group, key) => (group[key] = (group[key] ?? 0) + 1);

const send = (path) =>
  new Promise((resolve) => {
    const started = performance.now();
    const headers = { host: values.host };
    if (values.fault && Math.random() < ratio) headers['x-fault-inject'] = values.fault;
    const req = http.get({ host: '127.0.0.1', port: number('port'), path, headers, agent, timeout: 10_000 }, (res) => {
      let body = '';
      res.on('data', (chunk) => (body += chunk));
      res.on('end', () => {
        latencies.push(performance.now() - started);
        add(seen.statuses, res.statusCode);
        try {
          const { version } = JSON.parse(body);
          if (version) add(seen.versions, version);
        } catch {
          // not JSON, for example an error page of the gateway
        }
        resolve();
      });
    });
    req.on('timeout', () => req.destroy(new Error('timeout')));
    req.on('error', (error) => {
      add(seen.statuses, error.code ?? error.message);
      resolve();
    });
  });

const pending = new Set();
const begin = performance.now();
for (let i = 0; i < total; i += 1) {
  const wait = begin + (i * 1000) / rps - performance.now();
  if (wait > 0) await sleep(wait);
  seen.requests += 1;
  const request = send(paths[i % paths.length]).finally(() => pending.delete(request));
  pending.add(request);
}
await Promise.all(pending);
agent.destroy();

latencies.sort((a, b) => a - b);
const quantile = (q) => Math.round(latencies[Math.min(latencies.length - 1, Math.floor(q * latencies.length))] ?? 0);
const ok = seen.statuses[200] ?? 0;
console.log(
  JSON.stringify(
    {
      ...seen,
      successRate: seen.requests ? Number((ok / seen.requests).toFixed(5)) : null,
      latencyMs: { p50: quantile(0.5), p95: quantile(0.95), p99: quantile(0.99) },
      seconds: Math.round((performance.now() - begin) / 1000),
    },
    null,
    2,
  ),
);
