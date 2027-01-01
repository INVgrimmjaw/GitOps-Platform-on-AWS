import { readFile } from 'node:fs/promises';
import path from 'node:path';

export interface SecretStatus {
  configured: boolean;
  loaded: boolean;
  /** Version label stored beside the secret. Safe to show; the secret value never is. */
  revision: string | null;
}

/**
 * Reads the mounted secret on each call. Kubernetes updates mounted secrets in place, so a rotated
 * value is picked up without a restart and without triggering a rollout.
 */
export async function readSecretStatus(directory: string | undefined): Promise<SecretStatus> {
  if (!directory) return { configured: false, loaded: false, revision: null };
  try {
    const [apiKey, revision] = await Promise.all([
      readFile(path.join(directory, 'api-key'), 'utf8'),
      readFile(path.join(directory, 'revision'), 'utf8'),
    ]);
    return { configured: true, loaded: apiKey.trim().length > 0, revision: revision.trim() || null };
  } catch {
    return { configured: true, loaded: false, revision: null };
  }
}
