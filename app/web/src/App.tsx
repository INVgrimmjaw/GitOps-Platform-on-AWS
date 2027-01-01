import { useEffect, useState } from 'react';
import { type ApiSnapshot, fetchSnapshot } from './api';

type State =
  | { kind: 'loading' }
  | { kind: 'available'; snapshot: ApiSnapshot; checkedAt: Date }
  | { kind: 'unavailable'; reason: string; checkedAt: Date };

const labels = { loading: 'Checking', ok: 'Healthy', degraded: 'Degraded', unavailable: 'Unavailable' } as const;

export function App({ pollMs = 5_000 }: { pollMs?: number }) {
  const [state, setState] = useState<State>({ kind: 'loading' });

  useEffect(() => {
    const controller = new AbortController();
    let timer: ReturnType<typeof setTimeout>;

    // The next check is planned only after the current one ends, so slow answers never pile up.
    const poll = async () => {
      try {
        const snapshot = await fetchSnapshot(controller.signal);
        setState({ kind: 'available', snapshot, checkedAt: new Date() });
      } catch (error) {
        if (controller.signal.aborted) return;
        const reason = error instanceof Error ? error.message : 'Unknown error';
        setState({ kind: 'unavailable', reason, checkedAt: new Date() });
      }
      timer = setTimeout(() => void poll(), pollMs);
    };
    void poll();

    return () => {
      controller.abort();
      clearTimeout(timer);
    };
  }, [pollMs]);

  const level = state.kind === 'available' ? state.snapshot.status.status : state.kind;

  return (
    <main>
      <h1>Release status</h1>
      <p className={`status ${level}`} role="status">
        <span aria-hidden="true" className="dot" />
        API: {labels[level]}
      </p>
      <dl>
        <dt>Frontend version</dt>
        <dd>{__WEB_VERSION__}</dd>
        {state.kind === 'available' && (
          <>
            <dt>API version</dt>
            <dd>{state.snapshot.version.version}</dd>
            <dt>API commit</dt>
            <dd>{state.snapshot.version.commit}</dd>
            <dt>Environment</dt>
            <dd>{state.snapshot.version.environment}</dd>
            <dt>Secret revision</dt>
            <dd>{state.snapshot.status.secret.revision ?? 'not loaded'}</dd>
          </>
        )}
        {state.kind === 'unavailable' && (
          <>
            <dt>Reason</dt>
            <dd>{state.reason}</dd>
          </>
        )}
      </dl>
      {state.kind !== 'loading' && <p className="checked">Last checked at {state.checkedAt.toLocaleTimeString()}</p>}
    </main>
  );
}
