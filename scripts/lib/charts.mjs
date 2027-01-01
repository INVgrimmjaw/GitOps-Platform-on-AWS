// Reads the rendered Applications and prints one line for each Helm chart, for "helm template":
//   name|repo|chart|version|namespace|key=value key=value
import { readFileSync } from 'node:fs';

for (const doc of readFileSync(0, 'utf8').split(/^---$/m)) {
  if (!/^kind: Application$/m.test(doc) || !/^ {6}chart: /m.test(doc)) continue;
  const get = (pattern) => doc.match(pattern)?.[1] ?? '';
  const parameters = [...doc.matchAll(/- name: (\S+)\n\s+value: "(.*)"/g)].map(([, key, value]) => `${key}=${value}`);
  console.log(
    [
      get(/^ {2}name: (\S+)/m),
      get(/^ {4}- repoURL: (\S+)\n {6}chart:/m),
      get(/^ {6}chart: (\S+)/m),
      get(/^ {6}chart: .*\n {6}targetRevision: "?([^"\n]+)/m),
      get(/^ {4}namespace: (\S+)/m),
      parameters.join(' '),
    ].join('|'),
  );
}
