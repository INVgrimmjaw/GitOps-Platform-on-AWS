/**
 * Must be the first import of the server, so that http and express are patched before use.
 * Does nothing unless OTEL_EXPORTER_OTLP_ENDPOINT is set.
 */
import { OTLPTraceExporter } from '@opentelemetry/exporter-trace-otlp-proto';
import { ExpressInstrumentation } from '@opentelemetry/instrumentation-express';
import { HttpInstrumentation } from '@opentelemetry/instrumentation-http';
import { NodeSDK } from '@opentelemetry/sdk-node';

function start(): NodeSDK | undefined {
  if (!process.env['OTEL_EXPORTER_OTLP_ENDPOINT']) return undefined;
  const managementPort = Number(process.env['MANAGEMENT_PORT'] ?? 9464);
  const sdk = new NodeSDK({
    serviceName: process.env['OTEL_SERVICE_NAME'] ?? 'sample-api',
    traceExporter: new OTLPTraceExporter(),
    // Metrics are scraped by Prometheus from /metrics, not pushed.
    metricReaders: [],
    instrumentations: [
      new HttpInstrumentation({
        // Probes and scrapes would drown the real traffic.
        ignoreIncomingRequestHook: (req) => req.socket.localPort === managementPort,
      }),
      new ExpressInstrumentation(),
    ],
  });
  sdk.start();
  return sdk;
}

const sdk = start();

/** Sends the spans that are still buffered. Never blocks shutdown on a dead collector. */
export async function stopTracing(): Promise<void> {
  await sdk?.shutdown().catch(() => undefined);
}
