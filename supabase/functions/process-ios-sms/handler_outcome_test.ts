import { assert, assertEquals } from 'https://deno.land/std@0.224.0/assert/mod.ts';
import { handleProcessIosSms } from './index.ts';

// Handler-level pins for the binary capture outcome (WP4-Lite): status is only
// ever processed | rejected | duplicate for NEW captures, AI calls are counted
// through a stubbed fetch, and replay / response shape are unchanged.

import { fakeCapture } from './capture_rpc_fake.ts';

// The capture_* RPCs are modelled by capture_rpc_fake.ts (SQL proofs: supabase/tests/
// capture_state_machine_p1.sql). `captures` = stored processed_captures rows,
// `state.inserts` = claims that created/re-claimed a lease.
function fakeSupabase(opts: { aiConsent?: boolean; duplicateOf?: string; apnsToken?: string } = {}) {
  // H1: an ownerless (build-50) upload is only eligible for an install with proven single-owner history.
  const OWNER = '00000000-0000-0000-0000-00000000a001';
  const fake = fakeCapture({
    device: { user_id: OWNER, consent_owner_uid: OWNER, ai: opts.aiConsent ?? true, apns_token: opts.apnsToken ?? null },
    duplicateOf: opts.duplicateOf,
  });
  return {
    state: {
      get inserts() {
        return fake.state.claims;
      },
      get writes() {
        return fake.state.writes;
      },
      get logs() {
        return fake.state.logs;
      },
    },
    captures: fake.state.rows,
    client: fake.client,
  };
}

function stubGemini(candidate: Record<string, unknown> | null) {
  const original = globalThis.fetch;
  const previousKey = Deno.env.get('GEMINI_API_KEY');
  Deno.env.set('GEMINI_API_KEY', 'test-key');
  const stub = {
    calls: 0,
    restore: () => {
      globalThis.fetch = original;
      if (previousKey == null) Deno.env.delete('GEMINI_API_KEY');
      else Deno.env.set('GEMINI_API_KEY', previousKey);
    },
  };
  globalThis.fetch = (() => {
    stub.calls++;
    const body = candidate == null
      ? {}
      : { candidates: [{ content: { parts: [{ text: JSON.stringify(candidate) }] } }] };
    return Promise.resolve(new Response(JSON.stringify(body)));
  }) as typeof fetch;
  return stub;
}

function request(body: Record<string, unknown>): Request {
  return new Request('https://example.test/process-ios-sms', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    // build 50 always sends receivedAt; the server ignores it for ownership (H1)
    body: JSON.stringify({
      schema_version: 1,
      installId: 'i',
      deviceSecret: 's',
      receivedAt: new Date().toISOString(),
      ...body,
    }),
  });
}

const deps = (fake: ReturnType<typeof fakeSupabase>) => ({
  createServiceClient: (() => fake.client) as never,
  verifyDevice: (() => Promise.resolve({ ok: true, installIdHash: 'h', userId: null })) as never,
});

async function call(
  fake: ReturnType<typeof fakeSupabase>,
  body: Record<string, unknown>,
  candidate: Record<string, unknown> | null = null,
) {
  const stub = stubGemini(candidate);
  try {
    const res = await handleProcessIosSms(request(body), deps(fake));
    return { status: res.status, json: await res.json(), calls: stub.calls };
  } finally {
    stub.restore();
  }
}

const RESOLVED = 'Purchase of EGP 250.00 at CARREFOUR with card ending 1234 on 2026-09-07';
const UNRESOLVED = 'Purchase $20.00 at SHOP';
const GOOD_AI = {
  amount: 20,
  amount_text: '20.00',
  currency: 'USD',
  merchant: 'SHOP',
  type: 'payment',
  direction: 'debit',
};

Deno.test('resolved capture: processed after consulting AI', async () => {
  const fake = fakeSupabase();
  const r = await call(fake, { payloadId: 'p1', sanitizedText: RESOLVED, allowAi: true }, GOOD_AI);
  assertEquals(r.calls, 1);
  assertEquals(r.json.capture.status, 'processed');
  assertEquals(r.json.capture.parsed.amount, 250);
});

Deno.test('clean card/ATM SMS without merchant: processed, consult AI only with consent', async () => {
  const texts = [
    'Debited SAR 50.00 from card ending 1234',
    'ATM withdrawal of SAR 500.00 card 1234',
    'تم خصم 50.00 ر.س من بطاقتك 1234',
  ];
  for (const [i, text] of texts.entries()) {
    for (const allowAi of [true, false]) {
      const r = await call(fakeSupabase(), { payloadId: `c${i}${allowAi}`, sanitizedText: text, allowAi }, GOOD_AI);
      assertEquals(r.calls, allowAi ? 1 : 0, text);
      assertEquals(r.json.capture.status, 'processed', text);
    }
  }
});

Deno.test('direction unknown: still goes to AI (one call) when allowed, rejected when not', async () => {
  // Follow-up 4: "was used for" now names a debit; "transaction of" names no direction.
  const text = 'Your card 1234 transaction of EGP 99.50';
  const ai = { amount: 99.5, amount_text: '99.50', currency: 'EGP', type: 'payment', direction: 'debit' };
  const a = await call(fakeSupabase(), { payloadId: 'u1', sanitizedText: text, allowAi: true }, ai);
  assertEquals(a.calls, 1);
  const b = await call(fakeSupabase(), { payloadId: 'u2', sanitizedText: text, allowAi: false }, ai);
  assertEquals([b.calls, b.json.capture.status], [0, 'rejected']);
});

Deno.test('unresolved + AI allowed + validator pass: processed after exactly one AI call', async () => {
  const fake = fakeSupabase();
  const r = await call(fake, { payloadId: 'p2', sanitizedText: UNRESOLVED, allowAi: true }, GOOD_AI);
  assertEquals(r.calls, 1);
  assertEquals(r.json.capture.status, 'processed');
  assertEquals(r.json.capture.parsed.currency, 'USD');
  assertEquals(r.json.capture.parsed.parserSource, 'ai_hybrid');
});

Deno.test('unresolved + AI candidate fails validation: rejected', async () => {
  const fake = fakeSupabase();
  const r = await call(fake, { payloadId: 'p3', sanitizedText: UNRESOLVED, allowAi: true }, {
    ...GOOD_AI,
    amount: 21,
    amount_text: '21.00',
  });
  assertEquals(r.calls, 1);
  assertEquals(r.json.capture.status, 'rejected');
  // The legacy response never carried sanitized_text (its select list omitted
  // it); the sanitized text is stored for delivery via sync-captures only.
  assertEquals(fake.captures.get('p3')!.sanitized_text, UNRESOLVED);
  assertEquals(r.json.capture.notification.type, 'received');
});

Deno.test('unresolved + AI not requested: zero AI calls, rejected', async () => {
  const r = await call(fakeSupabase(), { payloadId: 'p4', sanitizedText: UNRESOLVED }, GOOD_AI);
  assertEquals(r.calls, 0);
  assertEquals(r.json.capture.status, 'rejected');
});

Deno.test('unresolved + AI consent not granted server-side: zero AI calls, rejected', async () => {
  const r = await call(fakeSupabase({ aiConsent: false }), {
    payloadId: 'p5',
    sanitizedText: UNRESOLVED,
    allowAi: true,
  }, GOOD_AI);
  assertEquals(r.calls, 0);
  assertEquals(r.json.capture.status, 'rejected');
});

Deno.test('ignored message: zero AI calls, rejected (not_parseable)', async () => {
  const fake = fakeSupabase();
  const r = await call(fake, {
    payloadId: 'p6',
    sanitizedText: 'Your OTP is 123456 for EGP 10.00 purchase',
    allowAi: true,
  }, {
    amount: 10,
    amount_text: '10.00',
    currency: 'EGP',
    type: 'payment',
  });
  assertEquals(r.calls, 0);
  assertEquals(r.json.capture.status, 'rejected');
  assertEquals(fake.captures.get('p6')!.failure_reason, 'not_parseable');
});

Deno.test('no new capture is ever needs_review (regardless of AI confidence or missing category)', async () => {
  const cases: Array<[string, boolean, Record<string, unknown> | null]> = [
    [RESOLVED, true, null],
    ['EGP 99.50 spent', false, null], // amount+currency+direction, no merchant: RESOLVED
    ['EGP 99.50 ZARA online', true, {
      amount: 99.5,
      amount_text: '99.50',
      currency: 'EGP',
      merchant: 'ZARA',
      confidence: 0.01,
    }],
    ['EGP 99.50 ZARA online', true, {
      amount: 99.5,
      amount_text: '99.50',
      currency: 'EGP',
      merchant: 'ZARA',
      confidence: 0.99,
    }],
    [UNRESOLVED, true, { ...GOOD_AI, confidence: 0.01 }],
    [UNRESOLVED, true, { ...GOOD_AI, confidence: 0.99 }],
  ];
  const seen: string[] = [];
  for (const [i, [text, allowAi, cand]] of cases.entries()) {
    const r = await call(fakeSupabase(), { payloadId: `n${i}`, sanitizedText: text, allowAi }, cand);
    seen.push(r.json.capture.status);
    assert(
      ['processed', 'rejected', 'duplicate'].includes(r.json.capture.status),
      `${text} -> ${r.json.capture.status}`,
    );
  }
  // low vs high AI confidence produce identical statuses
  assertEquals(seen[2], seen[3]);
  assertEquals(seen[4], seen[5]);
});

Deno.test('fingerprint duplicate still yields duplicate', async () => {
  const r = await call(fakeSupabase({ duplicateOf: 'other' }), { payloadId: 'd1', sanitizedText: RESOLVED }, null);
  assertEquals(r.json.capture.status, 'duplicate');
  assertEquals(r.json.capture.parsed.possibleDuplicateOfPayloadId, 'other');
});

Deno.test('idempotent replay returns the stored row: no new insert, no AI call', async () => {
  const fake = fakeSupabase();
  const first = await call(fake, { payloadId: 'r1', sanitizedText: UNRESOLVED, allowAi: true }, GOOD_AI);
  assertEquals(first.calls, 1);
  assertEquals(fake.state.inserts, 1);
  const second = await call(fake, { payloadId: 'r1', sanitizedText: UNRESOLVED, allowAi: true }, GOOD_AI);
  assertEquals(second.calls, 0);
  assertEquals(fake.state.inserts, 1);
  assertEquals(second.json.idempotent, true);
  assertEquals(second.json.capture.status, first.json.capture.status);
  assertEquals(second.json.capture.parsed, first.json.capture.parsed);
});

Deno.test('old-client request (snake_case, no allowAi/tz/locale): response shape unchanged', async () => {
  const r = await call(
    fakeSupabase(),
    { payload_id: 'o1', sms_text: RESOLVED, sender: 'BANK' },
    null,
  );
  assertEquals(r.status, 200);
  assertEquals(Object.keys(r.json).sort(), ['capture', 'pushSent']);
  assertEquals(r.json.pushSent, false);
  const capture = r.json.capture as Record<string, unknown>;
  for (
    const key of [
      'payload_id',
      'status',
      'parsed',
      'notification',
      'created_at',
      'apns_push_sent_at',
      'notification_log_id',
    ]
  ) {
    assert(key in capture, key);
  }
  const known = new Set([
    'amount',
    'amount_text',
    'currency',
    'type',
    'merchant',
    'category',
    'confidence',
    'duplicateStatus',
    'possibleDuplicateOfPayloadId',
    'possibleDuplicateOfTransactionId',
    'occurredAt',
    'last4',
    'direction',
    'comparisonTimestamp',
    'comparisonTimestampSource',
    'rawMessage',
    'senderId',
    'parserSource',
    'serverTransactionId',
  ]);
  for (const key of Object.keys(capture.parsed as Record<string, unknown>)) {
    assert(known.has(key), `unexpected parsed key ${key}`);
  }
  assertEquals(r.json.capture.status, 'processed');
});

Deno.test('native banner ownership persists and suppresses APNs and retries, including replay', async () => {
  const fake = fakeSupabase({ apnsToken: 'test-token' });
  const input = { payloadId: 'native-banner', sanitizedText: RESOLVED, localNotification: true };
  const first = await call(fake, input);
  assertEquals(first.status, 200);
  assertEquals(first.calls, 0); // no AI consent request and no APNs fetch
  assertEquals(first.json.pushSent, false);
  assertEquals(first.json.capture.notification.localDelivery, true);
  const replay = await call(fake, { ...input, localNotification: false });
  assertEquals(replay.json.idempotent, true);
  assertEquals(replay.calls, 0);
  assertEquals(replay.json.pushSent, false);
  assertEquals(replay.json.capture.notification.localDelivery, true);
});

Deno.test('AI-primary Shortcut gets a pending receipt before its verified result commits', async () => {
  const fake = fakeSupabase({ apnsToken: 'test-token' });
  const stub = stubGemini({
    is_transaction: true, amount: 250, amount_text: '250.00', currency: 'EGP',
    merchant: 'CARREFOUR', type: 'payment', direction: 'debit', category: 'groceries',
  });
  const background: Promise<unknown>[] = [];
  try {
    const body = { payloadId: 'primary-1', sanitizedText: RESOLVED,
      allowAi: true, analysis_mode: 'ai_primary_v1', backgroundAnalysis: true, muteSavedCapture: true };
    const res = await handleProcessIosSms(request(body), {
      ...deps(fake), waitUntil: (work) => background.push(work),
    });
    assertEquals(res.status, 202);
    assertEquals((await res.json()).state, 'in_progress');
    assertEquals(background.length, 1);
    await Promise.all(background);
    const saved = fake.captures.get('primary-1')!;
    assertEquals(saved.state, 'processed');
    const parsed = saved.parsed as Record<string, unknown>;
    assertEquals(parsed.amount, 250);
    assertEquals(parsed.parserSource, 'ai');
    assertEquals((saved.notification as Record<string, unknown>).muteSavedCapture, true);
    assertEquals(Boolean(saved.apns_push_sent_at), false);
    const replay = await handleProcessIosSms(request(body), deps(fake));
    assertEquals(replay.status, 200);
    assertEquals(stub.calls, 1);
  } finally {
    stub.restore();
  }
});

Deno.test('AI-primary failed extraction is kept for review without local substitution', async () => {
  const fake = fakeSupabase();
  const result = await call(fake, {
    payloadId: 'primary-uncertain', sanitizedText: RESOLVED,
    allowAi: true, analysis_mode: 'ai_primary_v1',
  }, { is_transaction: true, amount: 9999, amount_text: '9999', currency: 'EGP',
    type: 'payment', direction: 'debit', category: 'groceries' });
  assertEquals(result.calls, 3);
  assertEquals(result.json.capture.status, 'rejected');
  assertEquals(result.json.capture.parsed.amount, undefined);
  // Gemini-first phase 2: it needs the user, so it is announced as such
  // (never as saved); no APNs token here, so no push went out.
  assertEquals(result.json.capture.notification.analysisState, 'needs_confirmation');
  assertEquals(result.json.pushSent, false);
  assertEquals(fake.captures.get('primary-uncertain')!.state, 'rejected');
});

// ── Gemini-first phase 2: one push per financial outcome ─────────────────────

Deno.test('phase 2: a saved AI-primary capture stores "saved" and, with no token, marks it not pushed', async () => {
  const fake = fakeSupabase();
  await call(fake, { payloadId: 'p2-saved', ...PRIMARY }, PRIMARY_GOOD_AI);
  const row = fake.captures.get('p2-saved')!;
  assertEquals(row.state, 'processed');
  const n = row.notification as Record<string, unknown>;
  assertEquals(n.analysisState, 'saved');
  assertEquals(n.title, 'Saved: expense 250.00 EGP');
  assertEquals(n.type, 'new_transaction');
  const mark = fake.state.writes.find((w) => w.table === 'processed_captures' && w.op === 'update');
  assertEquals((mark!.row!.notification as Record<string, unknown>).pushed, false);
});

Deno.test('phase 2: a declined message is "not added" with its reason and a push is queued', async () => {
  const fake = fakeSupabase({ apnsToken: 'token-1' });
  await call(fake, { payloadId: 'p2-declined', ...PRIMARY,
    sanitizedText: 'Your purchase of EGP 250.00 at CARREFOUR was declined due to insufficient funds' },
  { is_transaction: false, message_type: 'declined_or_failed', reason_code: 'declined' });
  const row = fake.captures.get('p2-declined')!;
  const n = row.notification as Record<string, unknown>;
  assertEquals(n.analysisState, 'not_added');
  assertEquals(n.reasonCode, 'declined');
  assertEquals(n.body, 'A declined or failed operation; no money moved');
  assertEquals(fake.state.logs.length, 1, 'one push handed off');
});

Deno.test('phase 2: an OTP or an advert gets no push and no stored notification', async () => {
  for (const [id, text, verdict] of [
    ['p2-otp', 'Your verification code is 482913. Do not share it.',
      { is_transaction: false, message_type: 'otp_or_security', reason_code: 'otp' }],
    ['p2-promo', 'Get 20% cashback on all purchases this weekend with your CIB card!',
      { is_transaction: false, message_type: 'marketing', reason_code: 'promo' }],
  ] as const) {
    const fake = fakeSupabase({ apnsToken: 'token-1' });
    await call(fake, { payloadId: id, ...PRIMARY, sanitizedText: text }, verdict);
    const row = fake.captures.get(id)!;
    assertEquals(row.state, 'rejected', id);
    assertEquals((row.notification as Record<string, unknown>).title ?? '', '', id);
    assertEquals(fake.state.logs.length, 0, `${id}: no push`);
  }
});

// ── AI-primary: a provider outage is retryable, not a stored rejection ──────
// A capture the provider never judged (timeout / 429 / 5xx on every bounded
// attempt) used to be finalized `rejected`; capture_claim then replayed that
// stored rejection forever, so the outage was never recovered server-side.

function stubGeminiStatus(status: number) {
  const original = globalThis.fetch;
  const previousKey = Deno.env.get('GEMINI_API_KEY');
  Deno.env.set('GEMINI_API_KEY', 'test-key');
  const stub = {
    calls: 0,
    restore: () => {
      globalThis.fetch = original;
      if (previousKey == null) Deno.env.delete('GEMINI_API_KEY');
      else Deno.env.set('GEMINI_API_KEY', previousKey);
    },
  };
  globalThis.fetch = (() => {
    stub.calls++;
    return Promise.resolve(new Response('{}', { status }));
  }) as typeof fetch;
  return stub;
}

const PRIMARY = { sanitizedText: RESOLVED, allowAi: true, analysis_mode: 'ai_primary_v1' };
const PRIMARY_GOOD_AI = {
  is_transaction: true, amount: 250, amount_text: '250.00', currency: 'EGP',
  merchant: 'CARREFOUR', type: 'payment', direction: 'debit', category: 'groceries',
};

Deno.test('AI-primary provider outage is finalized retryable, then recovered by a replay', async () => {
  const fake = fakeSupabase();
  const outage = stubGeminiStatus(503);
  try {
    const res = await handleProcessIosSms(
      request({ payloadId: 'primary-outage', ...PRIMARY }), deps(fake));
    await res.json();
    assertEquals(outage.calls, 3, 'bounded provider attempts');
  } finally {
    outage.restore();
  }
  const stored = fake.captures.get('primary-outage')!;
  assertEquals(stored.state, 'retryable');
  assertEquals(stored.failure_reason, 'ai_unavailable');

  // Inside the backoff a replay returns the stored row and calls no provider.
  const early = await call(fake, { payloadId: 'primary-outage', ...PRIMARY }, PRIMARY_GOOD_AI);
  assertEquals(early.calls, 0);
  assertEquals(fake.captures.get('primary-outage')!.state, 'retryable');

  // Once due, the same payload id is re-claimed and analysed exactly once.
  stored.next_attempt_at = 0;
  const later = await call(fake, { payloadId: 'primary-outage', ...PRIMARY }, PRIMARY_GOOD_AI);
  assertEquals(later.calls, 1);
  const recovered = fake.captures.get('primary-outage')!;
  assertEquals(recovered.state, 'processed');
  assertEquals((recovered.parsed as Record<string, unknown>).amount, 250);
});

Deno.test('AI-primary: an answer the validator rejects stays a final review item', async () => {
  const fake = fakeSupabase();
  const result = await call(fake, { payloadId: 'primary-invalid', ...PRIMARY },
    { is_transaction: true, amount: 9999, amount_text: '9999', currency: 'EGP',
      type: 'payment', direction: 'debit', category: 'groceries' });
  assertEquals(result.calls, 3);
  assertEquals(fake.captures.get('primary-invalid')!.state, 'rejected');
});

Deno.test('AI-primary "not a transaction" stays final (never retried)', async () => {
  const fake = fakeSupabase();
  const result = await call(fake, { payloadId: 'primary-ignored', ...PRIMARY }, { is_transaction: false });
  assertEquals(result.calls, 1);
  assertEquals(fake.captures.get('primary-ignored')!.state, 'rejected');
});

Deno.test('LEN-1: a message the device measured over 2,000 characters is kept for review, whatever redaction left', async () => {
  // 2,001 UTF-16 units as received; the device redacted a long number, so the
  // text sent is shorter than the bound.
  const fake = fakeSupabase();
  const text = RESOLVED;
  const over = await call(fake, { payloadId: 'len-over', sanitizedText: text, allowAi: true, textLength: 2001 }, GOOD_AI);
  assertEquals(over.json.capture.status, 'rejected');
  assertEquals(over.json.capture.parsed.reviewReason, 'over_length');
  // At the bound, and without the field (older clients), it records as before.
  const at = await call(fakeSupabase(), { payloadId: 'len-at', sanitizedText: text, allowAi: true, textLength: 2000 }, GOOD_AI);
  assertEquals(at.json.capture.status, 'processed');
  const none = await call(fakeSupabase(), { payloadId: 'len-none', sanitizedText: text, allowAi: true }, GOOD_AI);
  assertEquals(none.json.capture.status, 'processed');
  // A bogus value is ignored.
  const bad = await call(fakeSupabase(), { payloadId: 'len-bad', sanitizedText: text, allowAi: true, textLength: '9999' }, GOOD_AI);
  assertEquals(bad.json.capture.status, 'processed');
});

Deno.test('dev siblings d: a single-transaction answer for a two-purchase message is kept for review', async () => {
  const text = 'Card *1111 used: SAR 64.00 at Oak Bakery; SAR 210.50 at Pine Books.';
  const r = await call(fakeSupabase(), { payloadId: 'two-buys', sanitizedText: text, allowAi: true }, {
    amount: 64, amount_text: '64.00', currency: 'SAR', merchant: 'Oak Bakery', type: 'payment', direction: 'debit',
  });
  assertEquals(r.json.capture.status, 'rejected');
  assertEquals(r.json.capture.parsed.reviewReason, 'multiple_amounts');
});
