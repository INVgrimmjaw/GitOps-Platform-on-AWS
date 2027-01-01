// Turns the queries of the canary analysis into promtool tests. The queries are read from the
// AnalysisTemplates, so the tests always check what the cluster will run.
//
//   node analysis-tests.mjs analysis.yaml... > tests.yaml
import { readFileSync } from 'node:fs';

const args = { namespace: 'sample-dev', 'canary-hash': 'new', 'min-requests': '20' };

function queries(file) {
  const text = readFileSync(file, 'utf8');
  const found = {};
  for (const [, name, body] of text.matchAll(/^ {4}- name: (success-rate|latency-p95)\n([\s\S]*?)(?=^ {4}- name: |$(?![\s\S]))/gm)) {
    const query = body.split(/^ {10}query: \|\n/m)[1];
    found[name] = query.replace(/\{\{args\.([a-z0-9-]+)\}\}/g, (_, key) => args[key] ?? '').replace(/\s+/g, ' ').trim();
  }
  if (!found['success-rate'] || !found['latency-p95']) throw new Error(`queries not found in ${file}`);
  return found;
}

const metric = { api: ['http_request_duration_seconds', 'status_code', ''], web: ['caddy_http_request_duration_seconds', 'code', ', server="public", handler="subroute"'] };

// Requests for each 10-second scrape. The stable version is always bad, to prove that it is ignored.
const scenarios = [
  { name: 'healthy', good: 10, bad: 0, fast: 1, success: 1, latency: 0.195 },
  { name: 'half of the requests fail', good: 5, bad: 5, fast: 1, success: 0.5, latency: 0.195 },
  { name: 'every request fails', good: 0, bad: 10, fast: 1, success: 0, latency: 0.195 },
  { name: 'slow', good: 10, bad: 0, fast: 0, success: 1, latency: 0.295 },
  { name: 'too few requests to judge', good: 1, bad: 1, fast: 1, success: null, latency: null },
  { name: 'no requests at all', good: null, bad: null, fast: 1, success: null, latency: null },
];

const lines = ['rule_files: []', 'evaluation_interval: 10s', 'tests:'];
for (const file of process.argv.slice(2)) {
  const app = file.includes('/web/') ? 'web' : 'api';
  const [name, codeLabel, extra] = metric[app];
  const query = queries(file);
  for (const s of scenarios) {
    lines.push(`  - name: "${app}: ${s.name}"`, '    interval: 10s', '    input_series:');
    const add = (suffix, hash, labels, step) =>
      lines.push(`      - series: '${name}_${suffix}{namespace="sample-dev", rollouts_pod_template_hash="${hash}"${extra}${labels}}'`, `        values: '0+${step}x30'`);
    add('count', 'old', `, ${codeLabel}="500"`, 100);
    // Caddy counts each request again for its other handlers. Those series must be ignored as well.
    if (app === 'web') lines.push(`      - series: '${name}_count{namespace="sample-dev", rollouts_pod_template_hash="new", server="public", handler="headers", code="500"}'`, "        values: '0+100x30'");
    if (s.good !== null) {
      const total = s.good + s.bad;
      if (s.good) add('count', 'new', `, ${codeLabel}="200"`, s.good);
      if (s.bad) add('count', 'new', `, ${codeLabel}="500"`, s.bad);
      add('bucket', 'new', ', le="0.1"', 0);
      add('bucket', 'new', ', le="0.2"', total * s.fast);
      add('bucket', 'new', ', le="0.3"', total);
      add('bucket', 'new', ', le="+Inf"', total);
    }
    lines.push('    promql_expr_test:');
    for (const [key, expected] of [['success-rate', s.success], ['latency-p95', s.latency]]) {
      lines.push(`      - expr: '${query[key]}'`, '        eval_time: 4m');
      lines.push(expected === null ? '        exp_samples: []' : `        exp_samples: [{ labels: '{}', value: ${expected} }]`);
    }
  }
}
console.log(lines.join('\n'));
