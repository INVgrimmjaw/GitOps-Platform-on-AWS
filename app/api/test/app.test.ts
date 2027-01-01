import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import request from 'supertest';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { build } from './helpers.js';

describe('public API', () => {
  it('reports the running version', async () => {
    const res = await request(build().app).get('/api/version').expect(200);
    expect(res.body).toEqual({ name: 'sample-api', version: '1.2.3', commit: 'abc1234', environment: 'local' });
  });

  it('validates input and explains what is wrong', async () => {
    const { app } = build();
    await request(app).get('/api/echo').query({ message: ' hi ' }).expect(200, { message: 'hi' });
    const res = await request(app).get('/api/echo').expect(400);
    expect(res.body.error).toBe('invalid_request');
    expect(res.body.issues).toHaveProperty('message');
    await request(app).get('/api/echo').query({ message: 'x'.repeat(201) }).expect(400);
  });

  it('returns JSON for unknown paths and sets security headers', async () => {
    const res = await request(build().app).get('/nope').expect(404, { error: 'not_found' });
    expect(res.headers).not.toHaveProperty('x-powered-by');
    expect(res.headers).toHaveProperty('content-security-policy');
  });

  it('keeps a valid request id and replaces an unsafe one', async () => {
    const { app } = build();
    const kept = await request(app).get('/api/version').set('x-request-id', 'req-42');
    expect(kept.headers['x-request-id']).toBe('req-42');
    const replaced = await request(app).get('/api/version').set('x-request-id', 'a b"{}');
    expect(replaced.headers['x-request-id']).toMatch(/^[0-9a-f-]{36}$/);
  });

  it('does not expose probes or metrics on the public port', async () => {
    const { app } = build();
    for (const url of ['/metrics', '/healthz', '/readyz']) await request(app).get(url).expect(404);
  });
});

describe('mounted secret', () => {
  let dir: string;
  beforeEach(async () => {
    dir = await mkdtemp(path.join(tmpdir(), 'secret-'));
  });
  afterEach(async () => {
    await rm(dir, { recursive: true, force: true });
  });

  it('is degraded while the secret is missing', async () => {
    const res = await request(build({ SECRET_DIR: dir }).app).get('/api/status').expect(200);
    expect(res.body).toMatchObject({ status: 'degraded', secret: { configured: true, loaded: false } });
  });

  it('picks up a rotated secret without a restart and never returns its value', async () => {
    const { app } = build({ SECRET_DIR: dir });
    await writeFile(path.join(dir, 'api-key'), 'first-value');
    await writeFile(path.join(dir, 'revision'), 'r1');
    const before = await request(app).get('/api/status');
    expect(before.body).toMatchObject({ status: 'ok', secret: { loaded: true, revision: 'r1' } });

    await writeFile(path.join(dir, 'api-key'), 'second-value');
    await writeFile(path.join(dir, 'revision'), 'r2\n');
    const after = await request(app).get('/api/status');
    expect(after.body.secret.revision).toBe('r2');
    expect(before.text + after.text).not.toMatch(/first-value|second-value/);
  });
});

describe('management endpoints', () => {
  it('separates liveness from readiness', async () => {
    const { management, lifecycle } = build();
    await request(management).get('/readyz').expect(200);
    lifecycle.ready = false;
    await request(management).get('/readyz').expect(503);
    await request(management).get('/healthz').expect(200);
  });

  it('labels metrics with the route pattern, not the raw path', async () => {
    const { app, management } = build();
    await request(app).get('/api/version');
    await request(app).get('/api/echo');
    await request(app).get('/random/path/123');
    const { text } = await request(management).get('/metrics').expect(200);
    expect(text).toContain('http_request_duration_seconds_count{method="GET",route="/api/version",status_code="200"} 1');
    expect(text).toContain('route="/api/echo",status_code="400"');
    expect(text).toContain('route="unmatched",status_code="404"');
    expect(text).not.toContain('/random/path');
    expect(text).toContain('app_build_info{version="1.2.3",commit="abc1234"} 1');
  });
});
