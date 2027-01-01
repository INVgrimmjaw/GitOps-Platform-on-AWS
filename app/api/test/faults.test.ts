import request from 'supertest';
import { describe, expect, it } from 'vitest';
import { loadConfig } from '../src/config.js';
import { build } from './helpers.js';

const on = { FAULT_INJECTION_ENABLED: 'true' };

describe('fault injection', () => {
  it('ignores the header unless it is enabled', async () => {
    await request(build().app).get('/api/version').set('x-fault-inject', 'error').expect(200);
  });

  it('fails one request on demand and records it as a 500', async () => {
    const { app, management } = build(on);
    await request(app).get('/api/version').set('x-fault-inject', 'error').expect(500, { error: 'injected_fault' });
    await request(app).get('/api/version').expect(200);
    const { text } = await request(management).get('/metrics');
    expect(text).toMatch(/http_request_duration_seconds_count\{[^}]*status_code="500"\} 1/);
  });

  it('adds latency on demand and ignores malformed headers', async () => {
    const { app } = build(on);
    const started = performance.now();
    await request(app).get('/api/version').set('x-fault-inject', 'latency=120').expect(200);
    expect(performance.now() - started).toBeGreaterThanOrEqual(115);
    await request(app).get('/api/version').set('x-fault-inject', 'latency=-1; drop').expect(200);
  });

  it('breaks the configured share of a release', async () => {
    const values = [0.1, 0.9];
    const { app } = build({ ...on, FAULT_ERROR_RATE: '0.5' }, () => values.shift() ?? 1);
    await request(app).get('/api/version').expect(500);
    await request(app).get('/api/version').expect(200);
  });
});

describe('configuration', () => {
  it('refuses fault injection in prod', () => {
    expect(() => loadConfig({ ...on, APP_ENV: 'prod' })).toThrow(/must not be enabled in prod/);
  });

  it('refuses fault settings that would silently do nothing', () => {
    expect(() => loadConfig({ FAULT_ERROR_RATE: '0.5' })).toThrow(/need FAULT_INJECTION_ENABLED/);
  });

  it('refuses invalid values', () => {
    expect(() => loadConfig({ PORT: 'eighty' })).toThrow(/PORT/);
    expect(() => loadConfig({ FAULT_INJECTION_ENABLED: 'yes' })).toThrow(/FAULT_INJECTION_ENABLED/);
  });
});
