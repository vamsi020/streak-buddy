-- S6 SQL verification suite: pulse_events, pulse_push, pulse_pull, and
-- claim_account_merge pulse lifecycle (ADR 012, ADR 013).
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running.

\set ON_ERROR_STOP on

BEGIN;

CREATE OR REPLACE FUNCTION pg_temp.assert_fails(
  p_label text,
  p_sql text,
  p_expected_sqlstate text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  EXECUTE p_sql;
  RAISE EXCEPTION 'FAIL [%]: expected error %, but statement succeeded',
    p_label, COALESCE(p_expected_sqlstate, 'ANY');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLSTATE = 'P0001' AND SQLERRM LIKE 'FAIL [%' THEN
      RAISE;
    END IF;
    IF p_expected_sqlstate IS NOT NULL AND SQLSTATE <> p_expected_sqlstate THEN
      RAISE EXCEPTION 'FAIL [%]: expected SQLSTATE %, got % (%)',
        p_label, p_expected_sqlstate, SQLSTATE, SQLERRM;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.assert_true(
  p_label text,
  p_condition boolean
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  IF p_condition IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL [%]: assertion evaluated to %', p_label, p_condition;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.set_jwt(p_user_id uuid)
RETURNS void
LANGUAGE sql
AS $$
  SELECT set_config('request.jwt.claims', json_build_object('sub', p_user_id::text, 'role', 'authenticated')::text, true);
$$;

-- ---------------------------------------------------------------------------
-- 1. Seed users, profiles, and bound devices (as migration/service role)
-- ---------------------------------------------------------------------------
-- User IDs:
--   Alice:  aaaa1111-1111-1111-1111-111111111111
--   Bob:    bbbb2222-2222-2222-2222-222222222222
--   Carol:  cccc3333-3333-3333-3333-333333333333 (merge target without envelope)
--   Dave:   dddd4444-4444-4444-4444-444444444444 (merge target WITH envelope)
--   Source: eeee5555-5555-5555-5555-555555555555 (merge source WITH envelope)

INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('aaaa1111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 's6-alice@example.invalid', false, now(), now()),
  ('bbbb2222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 's6-bob@example.invalid', false, now(), now()),
  ('cccc3333-3333-3333-3333-333333333333', 'authenticated', 'authenticated', 's6-carol@example.invalid', false, now(), now()),
  ('dddd4444-4444-4444-4444-444444444444', 'authenticated', 'authenticated', 's6-dave@example.invalid', false, now(), now()),
  ('eeee5555-5555-5555-5555-555555555555', 'authenticated', 'authenticated', 's6-src@example.invalid', true, now(), now());

INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle, is_primary, revoked_at, created_at, updated_at
) VALUES
  ('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', 'aaaa1111-1111-1111-1111-111111111111', 'anon_alice', 'fp_alice', 'Alice-0001', true, NULL, now(), now()),
  ('BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB', 'bbbb2222-2222-2222-2222-222222222222', 'anon_bob',   'fp_bob',   'Bob-0002',   true, NULL, now(), now()),
  ('EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE', 'eeee5555-5555-5555-5555-555555555555', 'anon_src',   'fp_src',   'Src-0005',   true, NULL, now(), now());

UPDATE public.profiles SET primary_device_key = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', display_handle = 'Alice-0001', anonymous_id = 'anon_alice', public_key_fingerprint = 'fp_alice' WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111';
UPDATE public.profiles SET primary_device_key = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB', display_handle = 'Bob-0002',   anonymous_id = 'anon_bob',   public_key_fingerprint = 'fp_bob'   WHERE user_id = 'bbbb2222-2222-2222-2222-222222222222';
UPDATE public.profiles SET primary_device_key = 'EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE', display_handle = 'Src-0005',   anonymous_id = 'anon_src',   public_key_fingerprint = 'fp_src'   WHERE user_id = 'eeee5555-5555-5555-5555-555555555555';

-- ---------------------------------------------------------------------------
-- 2. Verify anon is denied on pulse_push, pulse_pull, and pulse_events
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;

SELECT pg_temp.assert_fails(
  'anon denied on pulse_push',
  $$SELECT public.pulse_push('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', '[]'::jsonb)$$,
  '42501'
);

SELECT pg_temp.assert_fails(
  'anon denied on pulse_pull',
  $$SELECT public.pulse_pull('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', 0, 10)$$,
  '42501'
);

SELECT pg_temp.assert_fails(
  'anon denied on pulse_events',
  $$SELECT * FROM public.pulse_events$$,
  '42501'
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 3. Authenticated: pulse_events unreachable, quota 1/2/3 OK, 4th rejected
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;

SELECT pg_temp.assert_fails(
  'authenticated denied on pulse_events',
  $$SELECT * FROM public.pulse_events$$,
  '42501'
);

SELECT pg_temp.set_jwt('aaaa1111-1111-1111-1111-111111111111'::uuid);

DO $$
DECLARE
  v_res jsonb;
BEGIN
  -- Create writings 1, 2, 3 in week 2026-12-28 (client sends bogus author_id which must be ignored)
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000001',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000001',
          'author_id', 'bbbb2222-2222-2222-2222-222222222222',
          'question_id', 'q-sr-01',
          'body_ciphertext', 'Y3Qx',
          'body_nonce', 'bm9uY2Ux',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 0,
          'created_at', '2026-12-28T10:00:00.000Z',
          'updated_at', '2026-12-28T10:00:00.000Z',
          'deleted_at', NULL
        )
      ),
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000002',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000002',
          'question_id', NULL,
          'body_ciphertext', 'Y3Qy',
          'body_nonce', 'bm9uY2Uy',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 0,
          'created_at', '2026-12-29T10:00:00.000Z',
          'updated_at', '2026-12-29T10:00:00.000Z',
          'deleted_at', NULL
        )
      ),
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000003',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000003',
          'question_id', 'q-soc-01',
          'body_ciphertext', 'Y3Qz',
          'body_nonce', 'bm9uY2Uz',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 0,
          'created_at', '2026-12-30T10:00:00.000Z',
          'updated_at', '2026-12-30T10:00:00.000Z',
          'deleted_at', NULL
        )
      )
    )
  );

  PERFORM pg_temp.assert_true('create 1 applied rev 1',
    (v_res->'results'->0->>'status') = 'applied' AND (v_res->'results'->0->>'revision')::int = 1);
  PERFORM pg_temp.assert_true('create 2 applied rev 1',
    (v_res->'results'->1->>'status') = 'applied' AND (v_res->'results'->1->>'revision')::int = 1);
  PERFORM pg_temp.assert_true('create 3 applied rev 1',
    (v_res->'results'->2->>'status') = 'applied' AND (v_res->'results'->2->>'revision')::int = 1);

  -- 4th active writing in same week rejected with weekly_quota_exceeded
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000004',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000004',
          'question_id', NULL,
          'body_ciphertext', 'Y3Q0',
          'body_nonce', 'bm9uY2U0',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 0,
          'created_at', '2026-12-30T11:00:00.000Z',
          'updated_at', '2026-12-30T11:00:00.000Z',
          'deleted_at', NULL
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('4th writing rejected with weekly_quota_exceeded',
    (v_res->'results'->0->>'status') = 'rejected'
    AND (v_res->'results'->0->>'error_code') = 'weekly_quota_exceeded');
END $$;

-- Verify author_id always came from auth.uid(), never client payload
SELECT pg_temp.assert_true(
  'author_id forced to auth.uid()',
  (SELECT author_id = 'aaaa1111-1111-1111-1111-111111111111'::uuid
   FROM public.pulse_writings WHERE id = '20000000-0000-4000-8000-000000000001')
);

SELECT pg_temp.assert_true(
  '4th rejected writing not inserted',
  (SELECT count(*) = 0 FROM public.pulse_writings WHERE id = '20000000-0000-4000-8000-000000000004')
);

-- ---------------------------------------------------------------------------
-- 4. Replay idempotency, edit/extend at 3/3 (immutable week_key/created_at),
--    conflict rules (newer wins, tombstone wins ties), delete refill
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_res jsonb;
  v_row public.pulse_writings;
BEGIN
  -- Replay event 1 -> idempotent no-op, revision stays 1
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000001',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000001',
          'question_id', 'q-sr-01',
          'body_ciphertext', 'REPLAY_IGNORED',
          'body_nonce', 'bm9uY2Ux',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 0,
          'created_at', '2026-12-28T10:00:00.000Z',
          'updated_at', '2026-12-28T10:00:00.000Z',
          'deleted_at', NULL
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('replayed event returns applied rev 1',
    (v_res->'results'->0->>'status') = 'applied' AND (v_res->'results'->0->>'revision')::int = 1);

  -- Edit/extend writing 1 at 3/3 quota with different week_key/created_at:
  -- succeeds, bumps revision to 2, keeps original week_key & created_at immutable!
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000005',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000001',
          'question_id', 'q-sr-01',
          'body_ciphertext', 'Y3QxX2V4dGVuZGVk',
          'body_nonce', 'bm9uY2UxX2Iy',
          'cipher_version', 1,
          'week_key', '2026-12-21',
          'revision', 1,
          'created_at', '2026-12-21T12:00:00.000Z',
          'updated_at', '2026-12-30T12:00:00.000Z',
          'deleted_at', NULL
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('extend at 3/3 applied rev 2',
    (v_res->'results'->0->>'status') = 'applied' AND (v_res->'results'->0->>'revision')::int = 2);

  SELECT * INTO v_row FROM public.pulse_writings WHERE id = '20000000-0000-4000-8000-000000000001';
  PERFORM pg_temp.assert_true('extend updated ciphertext', v_row.body_ciphertext = 'Y3QxX2V4dGVuZGVk');
  PERFORM pg_temp.assert_true('week_key immutable on update', v_row.week_key = DATE '2026-12-28');
  PERFORM pg_temp.assert_true('created_at immutable on update', v_row.created_at = TIMESTAMPTZ '2026-12-28T10:00:00Z');

  -- Stale update (older updated_at) keeps server state & revision 2
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000006',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000001',
          'question_id', 'q-sr-01',
          'body_ciphertext', 'U1RBTEU',
          'body_nonce', 'c3RhbGU',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 1,
          'created_at', '2026-12-28T10:00:00.000Z',
          'updated_at', '2026-12-29T00:00:00.000Z',
          'deleted_at', NULL
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('stale update keeps rev 2',
    (v_res->'results'->0->>'status') = 'applied' AND (v_res->'results'->0->>'revision')::int = 2);
  SELECT * INTO v_row FROM public.pulse_writings WHERE id = '20000000-0000-4000-8000-000000000001';
  PERFORM pg_temp.assert_true('stale update did not overwrite body', v_row.body_ciphertext = 'Y3QxX2V4dGVuZGVk');

  -- Delete writing 2 at exact same updated_at timestamp (tombstone wins tie!)
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000007',
        'operation', 'delete',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000002',
          'question_id', NULL,
          'body_ciphertext', 'Y3Qy',
          'body_nonce', 'bm9uY2Uy',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 1,
          'created_at', '2026-12-29T10:00:00.000Z',
          'updated_at', '2026-12-29T10:00:00.000Z',
          'deleted_at', '2026-12-29T10:00:00.000Z'
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('tombstone wins tie -> rev 2',
    (v_res->'results'->0->>'status') = 'applied' AND (v_res->'results'->0->>'revision')::int = 2);
  SELECT * INTO v_row FROM public.pulse_writings WHERE id = '20000000-0000-4000-8000-000000000002';
  PERFORM pg_temp.assert_true('tombstone deleted_at set', v_row.deleted_at IS NOT NULL);

  -- Non-tombstone tie against tombstone keeps tombstone & rev 2
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000008',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000002',
          'question_id', NULL,
          'body_ciphertext', 'UkVTVVJSRUNU',
          'body_nonce', 'cmVz',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 1,
          'created_at', '2026-12-29T10:00:00.000Z',
          'updated_at', '2026-12-29T10:00:00.000Z',
          'deleted_at', NULL
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('non-tombstone tie keeps rev 2',
    (v_res->'results'->0->>'status') = 'applied' AND (v_res->'results'->0->>'revision')::int = 2);
  SELECT * INTO v_row FROM public.pulse_writings WHERE id = '20000000-0000-4000-8000-000000000002';
  PERFORM pg_temp.assert_true('tombstone preserved on tie', v_row.deleted_at IS NOT NULL);

  -- Retry 4th writing now that delete refilled slot -> applied rev 1!
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000004',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000004',
          'question_id', NULL,
          'body_ciphertext', 'Y3Q0',
          'body_nonce', 'bm9uY2U0',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'revision', 0,
          'created_at', '2026-12-30T11:00:00.000Z',
          'updated_at', '2026-12-30T11:00:00.000Z',
          'deleted_at', NULL
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('delete refills slot permitting 4th writing',
    (v_res->'results'->0->>'status') = 'applied' AND (v_res->'results'->0->>'revision')::int = 1);
END $$;

-- ---------------------------------------------------------------------------
-- 5. invalid_week_key vectors (Tuesday, outside [-14h, +14h]) & boundaries
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_res jsonb;
BEGIN
  -- Tuesday date rejected
  v_res := public.pulse_push(
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000010',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000010',
          'body_ciphertext', 'Y3Q',
          'body_nonce', 'bm9uY2U',
          'cipher_version', 1,
          'week_key', '2026-12-29',
          'created_at', '2026-12-29T12:00:00.000Z',
          'updated_at', '2026-12-29T12:00:00.000Z'
        )
      ),
      -- Outside +14h boundary (2026-12-27T09:59:59Z for week 2026-12-28)
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000011',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000011',
          'body_ciphertext', 'Y3Q',
          'body_nonce', 'bm9uY2U',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'created_at', '2026-12-27T09:59:59.000Z',
          'updated_at', '2026-12-27T09:59:59.000Z'
        )
      ),
      -- Outside -14h boundary (2026-12-28T14:00:00Z for week 2026-12-21)
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000012',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000012',
          'body_ciphertext', 'Y3Q',
          'body_nonce', 'bm9uY2U',
          'cipher_version', 1,
          'week_key', '2026-12-21',
          'created_at', '2026-12-28T14:00:00.000Z',
          'updated_at', '2026-12-28T14:00:00.000Z'
        )
      ),
      -- Exact -14h valid boundary (2026-12-28T13:59:59Z for week 2026-12-21)
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000013',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000013',
          'body_ciphertext', 'Y3Q',
          'body_nonce', 'bm9uY2U',
          'cipher_version', 1,
          'week_key', '2026-12-21',
          'created_at', '2026-12-28T13:59:59.000Z',
          'updated_at', '2026-12-28T13:59:59.000Z'
        )
      )
    )
  );

  PERFORM pg_temp.assert_true('tuesday week_key rejected',
    (v_res->'results'->0->>'error_code') = 'invalid_week_key');
  PERFORM pg_temp.assert_true('outside +14h rejected',
    (v_res->'results'->1->>'error_code') = 'invalid_week_key');
  PERFORM pg_temp.assert_true('outside -14h rejected',
    (v_res->'results'->2->>'error_code') = 'invalid_week_key');
  PERFORM pg_temp.assert_true('exact -14h accepted',
    (v_res->'results'->3->>'status') = 'applied');
END $$;

-- ---------------------------------------------------------------------------
-- 6. Cross-author writing_id rejected safely without overwriting
-- ---------------------------------------------------------------------------
SELECT pg_temp.set_jwt('bbbb2222-2222-2222-2222-222222222222'::uuid);

DO $$
DECLARE
  v_res jsonb;
BEGIN
  v_res := public.pulse_push(
    'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', '10000000-0000-4000-8000-000000000020',
        'operation', 'upsert',
        'writing', jsonb_build_object(
          'id', '20000000-0000-4000-8000-000000000001',
          'body_ciphertext', 'SEFDSw',
          'body_nonce', 'aGFjaw',
          'cipher_version', 1,
          'week_key', '2026-12-28',
          'created_at', '2026-12-28T10:00:00.000Z',
          'updated_at', '2026-12-31T10:00:00.000Z'
        )
      )
    )
  );
  PERFORM pg_temp.assert_true('cross-author writing_id rejected with invalid_payload',
    (v_res->'results'->0->>'status') = 'rejected'
    AND (v_res->'results'->0->>'error_code') = 'invalid_payload');
END $$;

-- Verify Alice's writing untouched and pulse_pull isolates callers
SELECT pg_temp.set_jwt('aaaa1111-1111-1111-1111-111111111111'::uuid);

SELECT pg_temp.assert_true(
  'alice writing untouched after bob cross-author push',
  (SELECT body_ciphertext = 'Y3QxX2V4dGVuZGVk' FROM public.pulse_writings WHERE id = '20000000-0000-4000-8000-000000000001')
);

-- ---------------------------------------------------------------------------
-- 7. pulse_pull returns caller writings (incl. tombstones) in server_rev order
--    with pagination cursor_rev & has_more
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_page1 jsonb;
  v_page2 jsonb;
  v_cursor bigint;
BEGIN
  v_page1 := public.pulse_pull('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', 0, 2);
  PERFORM pg_temp.assert_true('page 1 returns 2 writings', jsonb_array_length(v_page1->'writings') = 2);
  PERFORM pg_temp.assert_true('page 1 has_more = true', (v_page1->>'has_more')::boolean = true);
  PERFORM pg_temp.assert_true('page 1 server_rev ascending',
    (v_page1->'writings'->0->>'server_rev')::bigint < (v_page1->'writings'->1->>'server_rev')::bigint);

  v_cursor := (v_page1->>'cursor_rev')::bigint;
  v_page2 := public.pulse_pull('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', v_cursor, 10);
  PERFORM pg_temp.assert_true('page 2 returns remaining 3 writings (total 5 incl tombstone)',
    jsonb_array_length(v_page2->'writings') = 3);
  PERFORM pg_temp.assert_true('page 2 has_more = false', (v_page2->>'has_more')::boolean = false);
  PERFORM pg_temp.assert_true('tombstone included in pulse_pull',
    EXISTS (
      SELECT 1
      FROM jsonb_array_elements((v_page1->'writings') || (v_page2->'writings')) AS w
      WHERE w->>'id' = '20000000-0000-4000-8000-000000000002'
        AND w->>'deleted_at' IS NOT NULL
    ));
END $$;

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 8. claim_account_merge:
--    Case A: target has NO envelope -> source writings (>3/week combined) AND
--            source envelope both move to target.
--    Case B: target ALREADY has envelope -> source writings still move, target
--            envelope is preserved untouched!
-- ---------------------------------------------------------------------------

-- Seed Carol (no envelope) with 2 active writings in 2026-12-28
-- Seed Source (with envelope) with 2 active writings in 2026-12-28 (combined = 4 > 3!)
INSERT INTO public.pulse_writings (
  id, author_id, body_ciphertext, body_nonce, cipher_version, week_key, revision, created_at, updated_at
) VALUES
  ('30000000-0000-4000-8000-000000000001', 'cccc3333-3333-3333-3333-333333333333', 'Y2Fyb2wx', 'bm9uY2U', 1, DATE '2026-12-28', 1, TIMESTAMPTZ '2026-12-28T10:00:00Z', TIMESTAMPTZ '2026-12-28T10:00:00Z'),
  ('30000000-0000-4000-8000-000000000002', 'cccc3333-3333-3333-3333-333333333333', 'Y2Fyb2wy', 'bm9uY2U', 1, DATE '2026-12-28', 1, TIMESTAMPTZ '2026-12-28T11:00:00Z', TIMESTAMPTZ '2026-12-28T11:00:00Z'),
  ('30000000-0000-4000-8000-000000000003', 'eeee5555-5555-5555-5555-555555555555', 'c3JjMQ',   'bm9uY2U', 1, DATE '2026-12-28', 1, TIMESTAMPTZ '2026-12-29T10:00:00Z', TIMESTAMPTZ '2026-12-29T10:00:00Z'),
  ('30000000-0000-4000-8000-000000000004', 'eeee5555-5555-5555-5555-555555555555', 'c3JjMg',   'bm9uY2U', 1, DATE '2026-12-28', 1, TIMESTAMPTZ '2026-12-29T11:00:00Z', TIMESTAMPTZ '2026-12-29T11:00:00Z');

INSERT INTO public.pulse_key_envelopes (
  user_id, wrapped_dek_ciphertext, wrapped_dek_nonce, kdf_alg, kdf_params_json, kdf_salt, envelope_version
) VALUES
  ('eeee5555-5555-5555-5555-555555555555', 'src_wrapped_dek', 'src_nonce', 'argon2id', '{"m":65536}'::jsonb, 'src_salt', 1),
  ('dddd4444-4444-4444-4444-444444444444', 'dave_wrapped_dek', 'dave_nonce', 'argon2id', '{"m":65536}'::jsonb, 'dave_salt', 1);

DO $$
DECLARE
  v_merge jsonb;
BEGIN
  -- Case A: merge Source into Carol (no envelope)
  v_merge := public.claim_account_merge(
    'idem-s6-case-a',
    'eeee5555-5555-5555-5555-555555555555'::uuid,
    'cccc3333-3333-3333-3333-333333333333'::uuid,
    'EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE'
  );
  PERFORM pg_temp.assert_true('merge A status claimed', v_merge->>'status' = 'claimed');
END $$;

SELECT pg_temp.assert_true(
  'merge A keeps all 4 active writings in same week (> 3/week cap)',
  (SELECT count(*) = 4 FROM public.pulse_writings
   WHERE author_id = 'cccc3333-3333-3333-3333-333333333333'
     AND week_key = DATE '2026-12-28' AND deleted_at IS NULL)
);

SELECT pg_temp.assert_true(
  'merge A moved source envelope to target without envelope',
  (SELECT wrapped_dek_ciphertext = 'src_wrapped_dek'
   FROM public.pulse_key_envelopes
   WHERE user_id = 'cccc3333-3333-3333-3333-333333333333')
);

-- Case B: give Carol a fresh source user with an envelope and merge into Dave (who already has one)
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES ('ffff6666-6666-6666-6666-666666666666', 'authenticated', 'authenticated', 's6-src2@example.invalid', true, now(), now());

INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle, is_primary, revoked_at, created_at, updated_at
) VALUES
  ('FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF', 'ffff6666-6666-6666-6666-666666666666', 'anon_src2', 'fp_src2', 'Src2-0006', true, NULL, now(), now());

UPDATE public.profiles SET primary_device_key = 'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF', display_handle = 'Src2-0006', anonymous_id = 'anon_src2', public_key_fingerprint = 'fp_src2' WHERE user_id = 'ffff6666-6666-6666-6666-666666666666';

INSERT INTO public.pulse_writings (
  id, author_id, body_ciphertext, body_nonce, cipher_version, week_key, revision, created_at, updated_at
) VALUES
  ('40000000-0000-4000-8000-000000000001', 'ffff6666-6666-6666-6666-666666666666', 'c3JjMl8x', 'bm9uY2U', 1, DATE '2026-12-28', 1, TIMESTAMPTZ '2026-12-30T10:00:00Z', TIMESTAMPTZ '2026-12-30T10:00:00Z');

INSERT INTO public.pulse_key_envelopes (
  user_id, wrapped_dek_ciphertext, wrapped_dek_nonce, kdf_alg, kdf_params_json, kdf_salt, envelope_version
) VALUES
  ('ffff6666-6666-6666-6666-666666666666', 'src2_wrapped_dek', 'src2_nonce', 'argon2id', '{"m":65536}'::jsonb, 'src2_salt', 1);

DO $$
DECLARE
  v_merge jsonb;
BEGIN
  v_merge := public.claim_account_merge(
    'idem-s6-case-b',
    'ffff6666-6666-6666-6666-666666666666'::uuid,
    'dddd4444-4444-4444-4444-444444444444'::uuid,
    'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF'
  );
  PERFORM pg_temp.assert_true('merge B status claimed', v_merge->>'status' = 'claimed');
END $$;

SELECT pg_temp.assert_true(
  'merge B moved source writing to Dave',
  (SELECT count(*) = 1 FROM public.pulse_writings
   WHERE author_id = 'dddd4444-4444-4444-4444-444444444444'
     AND id = '40000000-0000-4000-8000-000000000001')
);

SELECT pg_temp.assert_true(
  'merge B preserved Dave existing envelope untouched',
  (SELECT wrapped_dek_ciphertext = 'dave_wrapped_dek'
   FROM public.pulse_key_envelopes
   WHERE user_id = 'dddd4444-4444-4444-4444-444444444444')
);

ROLLBACK;

\echo '005_pulse_push_pull_lifecycle.sql: PASS'