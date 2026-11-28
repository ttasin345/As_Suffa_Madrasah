-- Tightening after Supabase's security and performance checks.

-- The sign-up trigger is never meant to be called directly.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Approving admissions and submitting quizzes need a signed-in user.
-- (Both functions also check the person's role themselves.)
revoke execute on function public.approve_admission(uuid, uuid) from public, anon;
revoke execute on function public.submit_quiz(uuid, int[]) from public, anon;
grant  execute on function public.approve_admission(uuid, uuid) to authenticated;
grant  execute on function public.submit_quiz(uuid, int[]) to authenticated;

-- The small helpers (my_role, is_admin, teaches, studies_in, can_see_batch,
-- can_message) stay callable: the access rules run them as the visitor, and they
-- only answer questions about the visitor themselves.

-- Indexes for the links between tables, so lookups stay fast as data grows.
create index if not exists admission_requests_course_idx on public.admission_requests (course_id);
create index if not exists allowed_people_batch_idx     on public.allowed_people (batch_id);
create index if not exists announcements_author_idx     on public.announcements (author_id);
create index if not exists announcements_batch_idx      on public.announcements (batch_id);
create index if not exists attendance_student_idx       on public.attendance (student_id);
create index if not exists batch_members_student_idx    on public.batch_members (student_id);
create index if not exists batches_course_idx           on public.batches (course_id);
create index if not exists batches_teacher_idx          on public.batches (teacher_id);
create index if not exists class_sessions_batch_idx     on public.class_sessions (batch_id);
create index if not exists fee_payments_student_idx     on public.fee_payments (student_id);
create index if not exists homework_batch_idx           on public.homework (batch_id);
create index if not exists lessons_semester_idx         on public.lessons (semester_id);
create index if not exists messages_from_idx            on public.messages (from_id);
create index if not exists messages_to_idx              on public.messages (to_id);
create index if not exists quiz_attempts_student_idx    on public.quiz_attempts (student_id);
create index if not exists quizzes_batch_idx            on public.quizzes (batch_id);
create index if not exists semesters_course_idx         on public.semesters (course_id);
create index if not exists submissions_student_idx      on public.submissions (student_id);
