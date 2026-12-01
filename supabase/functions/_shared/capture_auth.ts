import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

export const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
};

export function serviceClient() {
  return createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );
}

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json',
    },
  });
}

export async function sha256Hex(value: string): Promise<string> {
  const data = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');
}

export async function installHash(installId: string): Promise<string> {
  return (await sha256Hex(installId)).slice(0, 32);
}

export function readString(data: Record<string, unknown>, ...keys: string[]): string {
  for (const key of keys) {
    const value = data[key];
    if (typeof value === 'string' && value.trim()) return value.trim();
  }
  return '';
}

// A client transition generation: a non-negative safe integer, else 0 (old clients send none;
// a 0 write can never widen past a recorded revoke, see the 0110 RPCs).
export function readGeneration(data: Record<string, unknown>, ...keys: string[]): number {
  for (const key of keys) {
    const value = data[key];
    if (typeof value === 'number' && Number.isSafeInteger(value) && value >= 0) return value;
  }
  return 0;
}

export type BoundedBody =
  | { ok: true; body: Record<string, unknown> }
  | { ok: false; reason: 'too_large' | 'invalid_json' | 'unsupported_media_type' };

// Read a request body as JSON with a hard byte ceiling, WITHOUT trusting
// Content-Length (which may be absent or forged). Streams the body and aborts
// the moment the cumulative ACTUAL bytes exceed maxBytes, so an attacker cannot
// force an oversized read by lying about (or omitting) Content-Length. Bytes are
// counted before UTF-8 decoding, so multi-byte input cannot slip past the cap.
export async function readBoundedJsonBody(
  req: Request,
  maxBytes: number,
): Promise<BoundedBody> {
  const contentType = req.headers.get('content-type') ?? '';
  if (contentType && !contentType.toLowerCase().includes('application/json')) {
    return { ok: false, reason: 'unsupported_media_type' };
  }
  const reader = req.body?.getReader();
  if (!reader) return { ok: false, reason: 'invalid_json' };
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!value) continue;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        return { ok: false, reason: 'too_large' };
      }
      chunks.push(value);
    }
  } catch {
    return { ok: false, reason: 'invalid_json' };
  }
  const merged = new Uint8Array(total);
  let offset = 0;
  for (const c of chunks) {
    merged.set(c, offset);
    offset += c.byteLength;
  }
  try {
    const text = new TextDecoder('utf-8').decode(merged);
    const parsed = JSON.parse(text);
    if (!parsed || typeof parsed !== 'object') return { ok: false, reason: 'invalid_json' };
    return { ok: true, body: parsed as Record<string, unknown> };
  } catch {
    return { ok: false, reason: 'invalid_json' };
  }
}

// Constant-time comparison for secret hashes — avoids leaking timing
// information via early-exit string equality (`!==`). Accepts `unknown` and
// never throws: a malformed value (wrong type, null, undefined) fails closed
// (returns false) rather than crashing the request. Both real callers always
// pass fixed-length (64-char) SHA-256 hex digests, so the length check below
// does not itself leak anything secret-dependent — length is not the secret.
export function timingSafeEqual(a: unknown, b: unknown): boolean {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

/// Authorizes a service-only worker request that presents its shared secret as
/// `Authorization: Bearer <secret>`. Fails closed when the configured secret is
/// empty (misconfiguration must never authorize), tolerates a missing header,
/// and compares in constant time. Pure and value-free so it can be unit-tested
/// without a live server or exposing the secret. Used by the account-purge
/// worker (PURGE_WORKER_SECRET, MALI-005).
export function bearerSecretAuthorized(
  authHeader: string | null | undefined,
  configuredSecret: string,
): boolean {
  if (!configuredSecret) return false;
  const header = authHeader ?? '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : '';
  return timingSafeEqual(token, configuredSecret);
}

export async function verifyDevice(
  supabase: ReturnType<typeof serviceClient>,
  installId: string,
  deviceSecret: string,
): Promise<
  | { ok: true; installIdHash: string; userId: string | null }
  | { ok: false; status: number; error: string }
> {
  if (!installId || !deviceSecret) {
    return { ok: false, status: 400, error: 'missing_device_credentials' };
  }
  const installIdHash = await installHash(installId);
  const deviceSecretHash = await sha256Hex(deviceSecret);
  const { data, error } = await supabase
    .from('capture_devices')
    .select('device_secret_hash, user_id, revoked_at')
    .eq('install_id_hash', installIdHash)
    .maybeSingle();
  if (error) return { ok: false, status: 500, error: 'device_lookup_failed' };
  if (!data || !timingSafeEqual(data.device_secret_hash, deviceSecretHash)) {
    return { ok: false, status: 401, error: 'invalid_device_secret' };
  }
  // A revoked credential is refused on EVERY device-authenticated endpoint
  // (checked after the secret so an unauthenticated caller learns nothing).
  if (data.revoked_at != null) {
    return { ok: false, status: 401, error: 'credential_revoked' };
  }
  await supabase
    .from('capture_devices')
    .update({ last_seen_at: new Date().toISOString() })
    .eq('install_id_hash', installIdHash);
  return { ok: true, installIdHash, userId: (data.user_id as string | null) ?? null };
}

export type UserJwt =
  | { ok: true; userId: string; client: ReturnType<typeof serviceClient> }
  | { ok: false; status: number; error: string };

/// Verifies the caller's Supabase user JWT (Authorization: Bearer). `client` is
/// an anon-key client that carries that JWT, so RPCs run as the user (auth.uid()).
export async function verifyUserJwt(req: Request): Promise<UserJwt> {
  const authHeader = req.headers.get('Authorization') ?? '';
  if (!authHeader.startsWith('Bearer ')) return { ok: false, status: 401, error: 'missing_jwt' };
  const client = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    { global: { headers: { Authorization: authHeader } } },
  );
  const { data: { user }, error } = await client.auth.getUser();
  if (error || !user) return { ok: false, status: 401, error: 'invalid_jwt' };
  return { ok: true, userId: user.id, client };
}

// Waits before repeating the rate-limit RPC after a transient 55P03.
const BUSY_RETRY_MS = [250, 500];

export async function bumpCaptureEndpointRateLimit(
  supabase: ReturnType<typeof serviceClient>,
  installIdHash: string,
  endpoint: string,
  limit: number,
): Promise<boolean> {
  const key = `${installIdHash}:${endpoint}`;
  const bump = () => supabase.rpc('bump_capture_rate_limit', {
    p_install_id_hash: key,
    p_limit: limit,
  });
  // 55P03: another request of the same account holds the account fence (the
  // app sends several at once). The call rolled back, so it is repeated.
  let atomic = await bump();
  for (const delayMs of BUSY_RETRY_MS) {
    if (atomic.error?.code !== '55P03') break;
    await new Promise((resolve) => setTimeout(resolve, delayMs));
    atomic = await bump();
  }
  if (!atomic.error && typeof atomic.data === 'boolean') return atomic.data;
  // Still busy: not a reason to fall back to the table, which this role may
  // not write (403).
  if (atomic.error?.code === '55P03') return false;

  const today = new Date().toISOString().slice(0, 10);
  const { data } = await supabase
    .from('capture_rate_limits')
    .select('call_count')
    .eq('install_id_hash', key)
    .eq('date', today)
    .maybeSingle();
  const current = (data?.call_count ?? 0) as number;
  if (current >= limit) return true;
  await supabase.from('capture_rate_limits').upsert({
    install_id_hash: key,
    date: today,
    call_count: current + 1,
  }, { onConflict: 'install_id_hash,date' });
  return false;
}
