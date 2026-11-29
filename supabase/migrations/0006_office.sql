-- 0006: the office records fees paid in cash, and a quiz can be taken only once.
-- Safe to run more than once. Paste into Supabase > SQL Editor and click Run.

-- ---------------------------------------------------------------------------
-- Cash payments
-- ---------------------------------------------------------------------------

-- "cash" joins bKash, Nagad and Rocket.
alter table public.fee_payments drop constraint if exists fee_payments_method_check;
alter table public.fee_payments
  add constraint fee_payments_method_check check (method in ('bkash', 'nagad', 'rocket', 'cash'));

-- The office may write a payment for any student (a cash fee, already confirmed).
-- Students still only report their own, as pending (policy "student reports payment").
drop policy if exists "office records payment" on public.fee_payments;
create policy "office records payment" on public.fee_payments
  for insert with check (public.is_admin());

-- Phone notifications: a confirmed payment written by the office tells the
-- student it was received, instead of telling the office about a "new" payment.
-- Only the fee_payments part differs from 0005_push.sql.
create or replace function public.push_on_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  who  text;
  what text;
  b    uuid;
  max_marks int;
begin
  case tg_table_name
  when 'announcements' then
    perform push_enqueue(
      case when new.batch_id is null then array(select id from profiles)
           else push_batch_people(new.batch_id) end,
      '📢 নতুন নোটিশ', new.title, jsonb_build_object('kind', 'notice', 'id', new.id));

  when 'messages' then
    select name into who from profiles where id = new.from_id;
    perform push_enqueue(array[new.to_id],
      '💬 ' || coalesce(who, 'নতুন বার্তা'), new.text, jsonb_build_object('kind', 'message', 'from', new.from_id));

  when 'homework' then
    perform push_enqueue(push_batch_students(new.batch_id),
      '📝 নতুন হোমওয়ার্ক', new.title || ' · জমা: ' || bn_time(new.due_at),
      jsonb_build_object('kind', 'homework', 'id', new.id));

  when 'quizzes' then
    perform push_enqueue(push_batch_students(new.batch_id),
      '❓ নতুন কুইজ', new.title, jsonb_build_object('kind', 'quiz', 'id', new.id));

  when 'class_sessions' then
    -- A weekly class is saved as one row per week: announce only the first.
    -- (The 15-minute reminder still comes for every week.)
    if not exists (
      select 1 from class_sessions c
      where c.batch_id = new.batch_id and c.title = new.title and c.id <> new.id
        and c.starts_at < new.starts_at
        and extract(epoch from new.starts_at - c.starts_at)::bigint % (7 * 86400) = 0
    ) then
      perform push_enqueue(push_batch_students(new.batch_id),
        '📅 নতুন ক্লাস', new.title || ' · ' || bn_time(new.starts_at),
        jsonb_build_object('kind', 'class', 'id', new.id));
    end if;

  when 'submissions' then
    select h.title, h.batch_id, h.max_marks into what, b, max_marks from homework h where h.id = new.homework_id;
    if tg_op = 'INSERT' then
      select name into who from profiles where id = new.student_id;
      perform push_enqueue(array(select teacher_id from batches where id = b),
        '📥 নতুন জমা', coalesce(who, '') || ' · ' || coalesce(what, ''),
        jsonb_build_object('kind', 'submission', 'id', new.id));
    elsif new.marks is not null and new.marks is distinct from old.marks then
      perform push_enqueue(array[new.student_id],
        '⭐ নম্বর দেওয়া হয়েছে',
        coalesce(what, 'হোমওয়ার্ক') || ': ' || bn_digits(new.marks || '/' || coalesce(max_marks, 10)),
        jsonb_build_object('kind', 'grade', 'id', new.id));
    end if;

  when 'fee_payments' then
    if tg_op = 'INSERT' and new.status = 'confirmed' then
      -- The office took the fee in cash: tell the student it was received.
      perform push_enqueue(array[new.student_id],
        '✅ ফি গ্রহণ করা হয়েছে',
        new.month || ' · ৳' || bn_digits(new.amount::text),
        jsonb_build_object('kind', 'payment', 'id', new.id));
    elsif tg_op = 'INSERT' then
      select name into who from profiles where id = new.student_id;
      perform push_enqueue(push_admins(),
        '💳 নতুন ফি জমা', coalesce(who, '') || ' · ৳' || bn_digits(new.amount::text) || ' · ' || new.month,
        jsonb_build_object('kind', 'payment', 'id', new.id));
    elsif new.status is distinct from old.status and new.status in ('confirmed', 'rejected') then
      perform push_enqueue(array[new.student_id],
        case when new.status = 'confirmed' then '✅ ফি গ্রহণ করা হয়েছে' else '⚠️ ফি গ্রহণ করা হয়নি' end,
        new.month || ' · ৳' || bn_digits(new.amount::text),
        jsonb_build_object('kind', 'payment', 'id', new.id));
    end if;

  when 'admission_requests' then
    perform push_enqueue(push_admins(),
      '🎓 নতুন ভর্তির আবেদন', new.name, jsonb_build_object('kind', 'admission', 'id', new.id));

  when 'hifz_records' then
    perform push_enqueue(array[new.student_id],
      '📖 হিফজ রেকর্ড',
      case new.kind when 'sabaq' then 'সবক' when 'sabqi' then 'সবকি' else 'মানযিল' end
        || ': সূরা ' || bn_digits(new.surah::text)
        || ', আয়াত ' || bn_digits(new.from_ayah || '–' || new.to_ayah),
      jsonb_build_object('kind', 'hifz', 'id', new.id));
  else
    null;
  end case;
  return null;
exception when others then
  raise warning 'push notification skipped: %', sqlerrm;
  return null;
end $$;

revoke execute on function public.push_on_change() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- One attempt per quiz
-- ---------------------------------------------------------------------------

-- Same as 0001_init.sql, but a second attempt is refused instead of replacing
-- the first score.
create or replace function public.submit_quiz(target_quiz uuid, answers int[]) returns int
language plpgsql security definer set search_path = public as $$
declare
  q public.quizzes;
  correct int[];
  score int := 0;
  total int;
begin
  select * into q from public.quizzes where id = target_quiz;
  if not found or not public.studies_in(q.batch_id) then raise exception 'not allowed'; end if;
  if exists (select 1 from public.quiz_attempts where quiz_id = target_quiz and student_id = auth.uid()) then
    raise exception 'quiz already taken';
  end if;
  select correct_indexes into correct from public.quiz_answers where quiz_id = target_quiz;
  total := coalesce(array_length(correct, 1), 0);
  for i in 1..total loop
    if answers[i] = correct[i] then score := score + 1; end if;
  end loop;
  insert into public.quiz_attempts (quiz_id, student_id, score, total)
  values (target_quiz, auth.uid(), score, total);
  return score;
end $$;

revoke execute on function public.submit_quiz(uuid, int[]) from public, anon;
grant  execute on function public.submit_quiz(uuid, int[]) to authenticated;
