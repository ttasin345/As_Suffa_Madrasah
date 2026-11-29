# Database tests

Checks the access rules (who can see and change what) on a plain local Postgres.

```bash
createdb lms_test
psql -d lms_test -f supabase/tests/stub_auth.sql \
     -f supabase/migrations/0001_init.sql \
     -f supabase/migrations/0003_hifz.sql \
     -f supabase/migrations/0004_live.sql \
     -f supabase/migrations/0005_push.sql \
     -f supabase/seed.sql \
     -f supabase/tests/rls_test.sql
```

The last line printed should be `ALL RLS CHECKS PASSED`.

Phone notification checks (who gets told about what) run the same way, with
`supabase/tests/push_test.sql` as the last file instead of `rls_test.sql`.
The last line printed should be `ALL PUSH CHECKS PASSED`.
