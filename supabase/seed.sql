-- Starting data: the two courses from the website, and the first office account.
-- Run after 0001_init.sql. Edit the phone number on the last lines first.

insert into public.courses (id, title, description, admission_fee, monthly_fee, sort) values
  ('quran', 'কুরআন শিক্ষা কোর্স',
   'নূরানী পদ্ধতিতে আরবি হরফ থেকে শুরু করে সহীহ তিলাওয়াত। প্রায় ৪ মাস।', null, null, 1),
  ('alema', 'বিশেষ আলেমা কোর্স',
   '৪ বছরের কোর্স, প্রতি বছর ৬ মাসের দুটি সেমিস্টার। আরবি ভাষা, নাহু-সরফ, ফিকহ ও তাফসীর।', 1000, 500, 2)
on conflict (id) do nothing;

with s as (
  insert into public.semesters (course_id, title, sort) values
    ('quran', 'ধাপ ১: হরফ ও হরকত', 1),
    ('quran', 'ধাপ ২: নূরানী ও প্রাথমিক তাজবীদ', 2),
    ('quran', 'ধাপ ৩: আমপারা ও কুরআন অনুশীলন', 3),
    ('quran', 'ধাপ ৪: সাবলীল তিলাওয়াত', 4),
    ('alema', 'দ্বীনি ফাউন্ডেশন (৪ মাস)', 1),
    ('alema', '১ম বছর: ভিত্তি স্থাপন', 2),
    ('alema', '২য় বছর: প্রয়োগ ও বিধান', 3),
    ('alema', '৩য় বছর: সাহিত্য ও অনুধাবন', 4),
    ('alema', '৪র্থ বছর: পূর্ণতা ও আত্মিক উন্নয়ন', 5)
  returning id, course_id, sort
)
insert into public.lessons (semester_id, title, sort)
select s.id, l.title, l.sort
from s
join (values
  ('quran', 1, 'আরবি হরফ পরিচিতি', 1), ('quran', 1, 'হরকত: যবর, যের, পেশ', 2),
  ('quran', 2, 'মাখরাজ', 1), ('quran', 2, 'মদ ও গুন্নাহ', 2),
  ('quran', 3, 'আমপারা', 1),
  ('quran', 4, 'গুরুত্বপূর্ণ সূরা মুখস্থ ও দোয়া', 1),
  ('alema', 1, 'কায়েদা', 1), ('alema', 1, 'সূরা ফাতিহা ও সূরা ফীল থেকে সূরা নাস (অর্থসহ)', 2),
  ('alema', 1, 'মাসনূন দোয়া (অর্থসহ)', 3), ('alema', 1, 'নামাজের মাসায়েল', 4),
  ('alema', 2, 'আরবি শিক্ষা ১ম ও ২য় খণ্ড', 1), ('alema', 2, 'মিযান', 2),
  ('alema', 2, 'মুনশাইব', 3), ('alema', 2, 'সাফওয়াতুল মাসাদির', 4),
  ('alema', 3, 'নাহবেমীর', 1), ('alema', 3, 'শরহু মিয়াতি আমিল', 2), ('alema', 3, 'ইলমুস সরফ', 3),
  ('alema', 4, 'হেদায়াতুন নাহু', 1), ('alema', 4, 'আল-কিরাআতুর রাশিদাহ', 2),
  ('alema', 4, 'নির্বাচিত কুরআন তরজমা', 3), ('alema', 4, 'নূরুল ইযাহ', 4),
  ('alema', 5, 'নির্বাচিত কুরআন তরজমা', 1), ('alema', 5, 'সংক্ষিপ্ত তাফসীর', 2), ('alema', 5, 'কাসাসুন নাবিয়্যিন', 3)
) as l(course_id, semester_sort, title, sort)
  on l.course_id = s.course_id and l.semester_sort = s.sort;

-- The first office (admin) account. Replace the number with the principal's
-- phone: country code, no plus sign, no spaces (e.g. 8801XXXXXXXXX).
insert into public.allowed_people (phone, name, role)
values ('8801XXXXXXXXX', 'প্রিন্সিপাল', 'admin')
on conflict (phone) do nothing;
