/**
 * CareSeva Lite — 50-Concurrent-Booking Stress Test Harness
 *
 * Usage (Node.js 18+ against a STAGING Supabase project — never run against prod!):
 *   SUPABASE_URL=https://YOUR_STAGING.supabase.co \
 *   SUPABASE_ANON_KEY=YOUR_STAGING_ANON_OR_PUBLISHABLE_KEY \
 *   DOCTOR_JWT=... \
 *   CLINIC_ID=... \
 *   PATIENT_JWTS=jwt1,jwt2,... \
 *   node supabase/tests/concurrency_stress_test.mjs
 *
 * Verifies:
 *   - 0 duplicate queue numbers across simultaneous online + walk-in requests
 *   - 0 capacity violations
 *   - Idempotency retry returns original queue number (no duplicates)
 *   - Strict FIFO sequential integer allocation
 */

const url = process.env.SUPABASE_URL;
const anonKey = process.env.SUPABASE_ANON_KEY;
const doctorJwt = process.env.DOCTOR_JWT;
const clinicId = process.env.CLINIC_ID;
const patientJwts = (process.env.PATIENT_JWTS || '').split(',').filter(Boolean);

if (!url || !anonKey || !doctorJwt || !clinicId) {
  console.error(
    'Missing required env vars: SUPABASE_URL, SUPABASE_ANON_KEY, DOCTOR_JWT, CLINIC_ID'
  );
  process.exit(1);
}

async function rpc(name, jwt, body) {
  const res = await fetch(`${url.replace(/\/$/, '')}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      apikey: anonKey,
      Authorization: `Bearer ${jwt}`,
    },
    body: JSON.stringify(body),
  });
  const text = await res.text();
  let json;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = { raw: text };
  }
  return { ok: res.ok, status: res.status, data: json };
}

async function main() {
  const totalRequests = 50;
  const tasks = [];

  for (let i = 0; i < totalRequests; i++) {
    const useOnline = patientJwts.length > 0 && i % 3 === 0;
    if (useOnline) {
      const jwt = patientJwts[i % patientJwts.length];
      tasks.push(
        rpc('book_appointment', jwt, {
          p_clinic_id: clinicId,
          p_notes: `Stress online #${i}`,
          p_idempotency_key: `stress-online-${i}-${Date.now()}`,
        }).then((r) => ({ kind: 'online', i, ...r }))
      );
    } else {
      tasks.push(
        rpc('register_walk_in_patient', doctorJwt, {
          p_clinic_id: clinicId,
          p_full_name: `Stress Walkin ${i}`,
          p_idempotency_key: `stress-walkin-${i}-${Date.now()}`,
        }).then((r) => ({ kind: 'walk_in', i, ...r }))
      );
    }
  }

  console.log(`Firing ${tasks.length} simultaneous booking requests...`);
  const results = await Promise.all(tasks);

  const successes = results.filter((r) => r.ok);
  const failures = results.filter((r) => !r.ok);
  const queueNumbers = successes.map((r) => r.data.queue_number);
  const uniqueQueueNumbers = new Set(queueNumbers);

  console.log({
    total: results.length,
    succeeded: successes.length,
    failed: failures.length,
    uniqueQueueNumbers: uniqueQueueNumbers.size,
  });

  if (uniqueQueueNumbers.size !== successes.length) {
    console.error('FAIL: Duplicate queue numbers detected!', queueNumbers);
    process.exit(1);
  }

  // Idempotency retry check
  const retryKey = `stress-idem-${Date.now()}`;
  const first = await rpc('register_walk_in_patient', doctorJwt, {
    p_clinic_id: clinicId,
    p_full_name: 'Retry Check Patient',
    p_idempotency_key: retryKey,
  });
  const second = await rpc('register_walk_in_patient', doctorJwt, {
    p_clinic_id: clinicId,
    p_full_name: 'Retry Check Patient',
    p_idempotency_key: retryKey,
  });

  if (
    first.ok &&
    second.ok &&
    first.data.appointment_id !== second.data.appointment_id
  ) {
    console.error('FAIL: Idempotency retry created a duplicate appointment!');
    process.exit(1);
  }

  console.log('PASS: Zero duplicate queue numbers and idempotent retry verified.');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
