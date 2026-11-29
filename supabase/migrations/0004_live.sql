-- Live updates and the weekly hifz leaderboard. Needs 0003_hifz.sql first.

-- Send row changes to the app as they happen (Supabase Realtime). Each person
-- still only receives the rows the access rules let them read.
do $$
declare t text;
begin
  foreach t in array array[
    'messages', 'announcements', 'homework', 'submissions', 'quizzes', 'quiz_attempts',
    'class_sessions', 'attendance', 'fee_payments', 'admission_requests', 'hifz_records',
    'batch_members', 'lessons'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Students can't read each other's hifz records, so the leaderboard for a
-- batch is worked out here: new ayahs accepted in the last 7 days, and in all.
create or replace function public.hifz_leaderboard(target_batch uuid)
returns table (student_id uuid, name text, week_ayahs int, total_ayahs int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.can_see_batch(target_batch) then
    raise exception 'not your batch' using errcode = '42501';
  end if;
  return query
    select p.id, p.name,
      (select count(distinct (r.surah, a))::int
         from hifz_records r, generate_series(r.from_ayah, r.to_ayah) a
        where r.student_id = p.id and r.kind = 'sabaq' and r.grade <> 'repeat'
          and r.recorded_on > current_date - 7),
      (select count(distinct (r.surah, a))::int
         from hifz_records r, generate_series(r.from_ayah, r.to_ayah) a
        where r.student_id = p.id and r.kind = 'sabaq' and r.grade <> 'repeat')
    from batch_members m
    join profiles p on p.id = m.student_id
    where m.batch_id = target_batch;
end $$;

revoke execute on function public.hifz_leaderboard(uuid) from public, anon;
grant  execute on function public.hifz_leaderboard(uuid) to authenticated;
