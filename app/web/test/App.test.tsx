import { render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { App } from '../src/App';

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });
const version = { version: '2.4.0', commit: 'abc1234', environment: 'dev' };
const healthy = { status: 'ok', uptimeSeconds: 5, secret: { configured: true, revision: 'r7' } };

function stubApi(answer: (path: string) => Response | Promise<Response>) {
  const mock = vi.fn(async (input: RequestInfo | URL) => answer(String(input)));
  vi.stubGlobal('fetch', mock);
  return mock;
}

describe('App', () => {
  it('shows both running versions and a healthy API', async () => {
    stubApi((path) => json(path.endsWith('version') ? version : healthy));
    render(<App />);
    expect(screen.getByRole('status')).toHaveTextContent('API: Checking');
    expect(await screen.findByText('2.4.0')).toBeInTheDocument();
    expect(screen.getByRole('status')).toHaveTextContent('API: Healthy');
    expect(screen.getByText('0.0.0-dev')).toBeInTheDocument();
    expect(screen.getByText('r7')).toBeInTheDocument();
  });

  it('shows a degraded API', async () => {
    const degraded = { ...healthy, status: 'degraded', secret: { configured: true, revision: null } };
    stubApi((path) => json(path.endsWith('version') ? version : degraded));
    render(<App />);
    await waitFor(() => expect(screen.getByRole('status')).toHaveTextContent('API: Degraded'));
    expect(screen.getByText('not loaded')).toBeInTheDocument();
  });

  it('keeps the frontend version visible when the API fails, then recovers', async () => {
    let failing = true;
    stubApi((path) => (failing ? json({}, 503) : json(path.endsWith('version') ? version : healthy)));
    render(<App pollMs={20} />);
    expect(await screen.findByText('API answered 503')).toBeInTheDocument();
    expect(screen.getByText('0.0.0-dev')).toBeInTheDocument();
    failing = false;
    await waitFor(() => expect(screen.getByRole('status')).toHaveTextContent('API: Healthy'));
  });

  it('stops polling after it is removed', async () => {
    const mock = stubApi((path) => json(path.endsWith('version') ? version : healthy));
    const { unmount } = render(<App pollMs={10} />);
    await screen.findByText('2.4.0');
    unmount();
    const calls = mock.mock.calls.length;
    await new Promise((resolve) => setTimeout(resolve, 60));
    expect(mock.mock.calls.length).toBe(calls);
  });
});
