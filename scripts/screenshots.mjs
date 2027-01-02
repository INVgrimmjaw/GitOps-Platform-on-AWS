// Takes the pictures for docs/images from the running local platform. Used by the workflow live-test.
//
//   npm install --prefix DIR playwright-core && PLAYWRIGHT_DIR=DIR node scripts/screenshots.mjs OUTPUT_DIR
//
// It reads the passwords of Grafana and Argo CD from the cluster, uses them to log in, and never prints them.
import { execFileSync, spawn } from "node:child_process";
import { mkdirSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";

const out = process.argv[2];
if (!out || !process.env.PLAYWRIGHT_DIR) throw new Error("usage: PLAYWRIGHT_DIR=DIR node scripts/screenshots.mjs OUTPUT_DIR");
const { chromium } = createRequire(path.resolve(process.env.PLAYWRIGHT_DIR, "x.js"))("playwright-core");
const root = path.resolve(import.meta.dirname, "..");
const cluster = ["--kubeconfig", path.join(root, ".local/kubeconfig"), "--context", "kind-gitops-platform"];
const secret = (namespace, name, key) =>
  Buffer.from(execFileSync("kubectl", [...cluster, "-n", namespace, "get", "secret", name, "-o", `jsonpath={.data.${key}}`], { encoding: "utf8" }), "base64").toString();

const forwards = [];
function forward(namespace, service, port) {
  const child = spawn("kubectl", [...cluster, "-n", namespace, "port-forward", `svc/${service}`, `:${port}`], { stdio: ["ignore", "pipe", "inherit"] });
  forwards.push(child);
  return new Promise((resolve, reject) => {
    child.stdout.on("data", (chunk) => {
      const local = /127\.0\.0\.1:(\d+)/.exec(String(chunk))?.[1];
      if (local) resolve(local);
    });
    child.on("exit", () => reject(new Error(`no port for ${service}`)));
  });
}

mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ channel: "chrome" });
try {
  const open = async (options = {}) => browser.newContext({ viewport: { width: 1280, height: 800 }, colorScheme: "light", ignoreHTTPSErrors: true, ...options });
  const shoot = async (context, url, name, wait = 6000) => {
    const page = await context.newPage();
    await page.goto(url, { waitUntil: "load" });
    await page.waitForTimeout(wait); // the dashboards load their data after the page
    await page.screenshot({ path: path.join(out, `${name}.png`) });
    console.log(`${name}: ${await page.title()}`);
    await page.close();
  };

  const grafana = `http://127.0.0.1:${await forward("monitoring", "kube-prometheus-stack-grafana", 80)}`;
  const grafanaContext = await open();
  const login = { user: secret("monitoring", "grafana-admin", "username"), password: secret("monitoring", "grafana-admin", "password") };
  const grafanaSession = await grafanaContext.request.post(`${grafana}/login`, { data: login });
  if (!grafanaSession.ok()) throw new Error(`Grafana login failed: ${grafanaSession.status()}`);
  for (const dashboard of ["sample-api", "releases"])
    await shoot(grafanaContext, `${grafana}/d/${dashboard}?kiosk&theme=light&from=now-15m&to=now&var-namespace=sample-local`, `grafana-${dashboard}`);

  const argo = `https://127.0.0.1:${await forward("argocd", "argocd-server", 443)}`;
  const argoContext = await open();
  const argoSession = await argoContext.request.post(`${argo}/api/v1/session`, { data: { username: "admin", password: secret("argocd", "argocd-initial-admin-secret", "password") } });
  if (!argoSession.ok()) throw new Error(`Argo CD login failed: ${argoSession.status()}`);
  await argoContext.addCookies([{ name: "argocd.token", value: (await argoSession.json()).token, url: argo }]);
  await shoot(argoContext, `${argo}/applications?view=list`, "argo-cd");
} finally {
  await browser.close();
  for (const child of forwards) child.kill();
}
