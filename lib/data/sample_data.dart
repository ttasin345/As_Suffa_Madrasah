import '../models/models.dart';
import 'app_state.dart';
import 'quran.dart';

/// Sample data so every screen can be tried before the backend exists.
/// Course content follows the academy website; people are made-up examples.
class SampleData {
  static void load(AppState s) {
    final now = DateTime.now();
    DateTime at(int dayOffset, int hour, [int minute = 0]) =>
        DateTime(now.year, now.month, now.day + dayOffset, hour, minute);

    s.courses.addAll([
      Course(
        id: 'quran',
        title: 'কুরআন শিক্ষা কোর্স',
        description:
            'নূরানী পদ্ধতিতে আরবি হরফ থেকে শুরু করে সহীহ তিলাওয়াত। প্রায় ৪ মাস।',
        semesters: [
          Semester(id: 'sem1', title: 'ধাপ ১: হরফ ও হরকত', lessons: [
            Lesson(id: 'q1', title: 'আরবি হরফ পরিচিতি', recordingUrl: 'rec', notesUrl: 'pdf'),
            Lesson(id: 'q2', title: 'হরকত: যবর, যের, পেশ', recordingUrl: 'rec', notesUrl: 'pdf'),
          ]),
          Semester(id: 'sem2', title: 'ধাপ ২: নূরানী ও প্রাথমিক তাজবীদ', lessons: [
            Lesson(id: 'q3', title: 'মাখরাজ', recordingUrl: 'rec'),
            Lesson(id: 'q4', title: 'মদ ও গুন্নাহ'),
          ]),
          Semester(id: 'sem3', title: 'ধাপ ৩: আমপারা ও কুরআন অনুশীলন', lessons: [
            Lesson(id: 'q5', title: 'সূরা ফাতিহা'),
          ]),
          Semester(id: 'sem4', title: 'ধাপ ৪: সাবলীল তিলাওয়াত', lessons: [
            Lesson(id: 'q6', title: 'গুরুত্বপূর্ণ সূরা মুখস্থ ও দোয়া'),
          ]),
        ],
      ),
      Course(
        id: 'alema',
        title: 'বিশেষ আলেমা কোর্স',
        description:
            '৪ বছরের কোর্স, প্রতি বছর ৬ মাসের দুটি সেমিস্টার। আরবি ভাষা, নাহু-সরফ, ফিকহ ও তাফসীর।',
        admissionFee: 1000,
        monthlyFee: 500,
        semesters: [
          Semester(id: 'sem5', title: 'দ্বীনি ফাউন্ডেশন (৪ মাস)', lessons: [
            Lesson(id: 'a1', title: 'কায়েদা', recordingUrl: 'rec', notesUrl: 'pdf'),
            Lesson(id: 'a2', title: 'সূরা ফাতিহা ও শেষ ১০ সূরা (অর্থসহ)', recordingUrl: 'rec'),
            Lesson(id: 'a3', title: 'মাসনূন দোয়া ও নামাজের মাসায়েল'),
          ]),
          Semester(id: 'sem6', title: '১ম বছর: ভিত্তি স্থাপন', lessons: [
            Lesson(id: 'a4', title: 'আরবি শিক্ষা ১ম খণ্ড'),
            Lesson(id: 'a5', title: 'মিযান ও মুনশাইব'),
            Lesson(id: 'a6', title: 'সাফওয়াতুল মাসাদির'),
          ]),
          Semester(id: 'sem7', title: '২য় বছর: প্রয়োগ ও বিধান', lessons: [
            Lesson(id: 'a7', title: 'নাহবেমীর'),
            Lesson(id: 'a8', title: 'শরহু মিয়াতি আমিল'),
          ]),
        ],
      ),
    ]);

    s.allowedPeople.addAll(const [
      AllowedPerson(phone: '01800000003', name: 'নতুন শিক্ষক (নমুনা)', role: UserRole.teacher),
    ]);

    s.batches.addAll(const [
      Batch(id: 'b1', name: 'কুরআন শিক্ষা — ভাইদের ব্যাচ', courseId: 'quran', gender: BatchGender.brothers, teacherId: 't1'),
      Batch(id: 'b2', name: 'আলেমা কোর্স — বোনদের ব্যাচ', courseId: 'alema', gender: BatchGender.sisters, teacherId: 't2'),
    ]);

    s.users.addAll(const [
      AppUser(id: 's1', name: 'আব্দুর রহমান (নমুনা ছাত্র)', phone: '01700000001', email: 'student@example.com', role: UserRole.student, batchIds: ['b1']),
      AppUser(id: 's2', name: 'ফাতিমা (নমুনা ছাত্রী)', phone: '01700000002', role: UserRole.student, batchIds: ['b2']),
      AppUser(id: 's3', name: 'উমর (নমুনা ছাত্র)', phone: '01700000003', role: UserRole.student, batchIds: ['b1']),
      AppUser(id: 't1', name: 'উস্তাদ (নমুনা শিক্ষক)', phone: '01800000001', email: 'teacher@example.com', role: UserRole.teacher, batchIds: ['b1']),
      AppUser(id: 't2', name: 'উস্তাযা (নমুনা শিক্ষিকা)', phone: '01800000002', role: UserRole.teacher, batchIds: ['b2']),
      AppUser(id: 'ad1', name: 'প্রিন্সিপাল (নমুনা)', phone: '01900000001', role: UserRole.admin),
    ]);

    s.sessions.addAll([
      ClassSession(id: 'c1', batchId: 'b1', title: 'মাখরাজ অনুশীলন', start: at(0, 21), duration: const Duration(hours: 1), meetingUrl: 'https://meet.google.com/'),
      ClassSession(id: 'c2', batchId: 'b1', title: 'ফজরের পর তিলাওয়াত', start: at(1, 5, 30), duration: const Duration(hours: 1), meetingUrl: 'https://meet.google.com/'),
      ClassSession(id: 'c3', batchId: 'b2', title: 'কায়েদা: পাঠ ৫', start: at(0, 21), duration: const Duration(hours: 1), meetingUrl: 'https://zoom.us/'),
      ClassSession(id: 'c4', batchId: 'b2', title: 'মাসনূন দোয়া', start: at(1, 21), duration: const Duration(hours: 1), meetingUrl: 'https://zoom.us/'),
      // Earlier classes: one with attendance taken, one still waiting for it.
      ClassSession(id: 'c5', batchId: 'b1', title: 'হরকত অনুশীলন', start: at(-3, 21), duration: const Duration(hours: 1), meetingUrl: 'https://meet.google.com/'),
      ClassSession(id: 'c6', batchId: 'b1', title: 'তানভীন ও সুকুন', start: at(-1, 21), duration: const Duration(hours: 1), meetingUrl: 'https://meet.google.com/'),
    ]);
    s.attendance['c5'] = {'s1'};

    s.homework.addAll([
      Homework(id: 'h1', batchId: 'b1', title: 'সূরা ফাতিহা তিলাওয়াত রেকর্ড', instructions: 'সূরা ফাতিহা ধীরে ধীরে তিলাওয়াত করে রেকর্ড পাঠান।', kind: HomeworkKind.recitation, due: at(2, 23)),
      Homework(id: 'h2', batchId: 'b1', title: 'মাখরাজ লিখিত প্রশ্ন', instructions: 'হলকের হরফগুলোর নাম লিখুন।', kind: HomeworkKind.written, due: at(4, 23)),
      Homework(id: 'h3', batchId: 'b2', title: 'কায়েদা পাঠ ৪ তিলাওয়াত', instructions: 'পাঠ ৪ পুরোটা পড়ে রেকর্ড পাঠান।', kind: HomeworkKind.recitation, due: at(1, 23)),
    ]);

    s.submissions.add(Submission(homeworkId: 'h1', studentId: 's3', submittedAt: at(0, 10), content: 'recitation_umar.m4a'));

    s.quizzes.addAll(const [
      Quiz(id: 'qz1', batchId: 'b1', title: 'হরফ চেনা কুইজ', questions: [
        QuizQuestion(question: '"ب" কোন হরফ?', options: ['তা', 'বা', 'ছা', 'নূন'], correctIndex: 1),
        QuizQuestion(question: 'যবর কোন দিকে থাকে?', options: ['হরফের উপরে', 'হরফের নিচে', 'হরফের সামনে'], correctIndex: 0),
        QuizQuestion(question: 'আরবি হরফ কয়টি?', options: ['২৬', '২৮', '২৯', '৩০'], correctIndex: 2),
      ]),
      Quiz(id: 'qz2', batchId: 'b2', title: 'মাসনূন দোয়া কুইজ', questions: [
        QuizQuestion(question: 'খাওয়ার শুরুতে কী বলতে হয়?', options: ['বিসমিল্লাহ', 'আলহামদুলিল্লাহ', 'সুবহানাল্লাহ'], correctIndex: 0),
        QuizQuestion(question: 'হাঁচি দিলে কী বলতে হয়?', options: ['আল্লাহু আকবার', 'আলহামদুলিল্লাহ', 'আস্তাগফিরুল্লাহ'], correctIndex: 1),
      ]),
    ]);

    s.announcements.addAll([
      Announcement(id: 'an1', batchId: null, title: 'নতুন সেমিস্টারে ভর্তি চলছে', body: 'কুরআন শিক্ষা ও আলেমা কোর্সে ভর্তি চলছে। অ্যাপ থেকেই আবেদন করুন।', postedAt: at(-1, 12), authorName: 'প্রিন্সিপাল (নমুনা)'),
      Announcement(id: 'an2', batchId: 'b1', title: 'আজ রাতের ক্লাস', body: 'আজ রাত ৯টায় মাখরাজ অনুশীলন হবে। সময়মতো যুক্ত হোন।', postedAt: at(0, 9), authorName: 'উস্তাদ (নমুনা শিক্ষক)'),
    ]);

    s.messages.addAll([
      Message(fromId: 's1', toId: 't1', text: 'আসসালামু আলাইকুম উস্তাদ, গতকালের রেকর্ডিং কোথায় পাব?', sentAt: at(-1, 20)),
      Message(fromId: 't1', toId: 's1', text: 'ওয়া আলাইকুমুস সালাম। কোর্সের "পাঠ" অংশে দেওয়া আছে।', sentAt: at(-1, 21)),
    ]);

    s.payments.addAll([
      FeePayment(id: 'p1', studentId: 's2', month: 'ভর্তি ফি', amount: 1000, method: PaymentMethod.bkash, transactionId: 'BK7X2Q9P', status: PaymentStatus.confirmed),
      FeePayment(id: 'p2', studentId: 's2', month: 'নভেম্বর ২০২৬', amount: 500, method: PaymentMethod.nagad, transactionId: 'NG55A1C3'),
    ]);


    // Umar is memorising Amma para (para 30), starting from An-Naba.
    s.hifzRecords.addAll([
      HifzRecord(id: 'hz1', studentId: 's3', date: at(-6, 6), kind: HifzKind.sabaq, surah: 78, fromAyah: 1, toAyah: 20, grade: HifzGrade.good, recordedById: 't1'),
      HifzRecord(id: 'hz2', studentId: 's3', date: at(-5, 6), kind: HifzKind.sabaq, surah: 78, fromAyah: 21, toAyah: 40, grade: HifzGrade.excellent, recordedById: 't1'),
      HifzRecord(id: 'hz3', studentId: 's3', date: at(-4, 6), kind: HifzKind.sabqi, surah: 78, fromAyah: 1, toAyah: 40, grade: HifzGrade.good, mistakes: 2, recordedById: 't1'),
      HifzRecord(id: 'hz4', studentId: 's3', date: at(-3, 6), kind: HifzKind.sabaq, surah: 79, fromAyah: 1, toAyah: 26, grade: HifzGrade.fair, mistakes: 4, note: 'মদের দিকে খেয়াল রাখো', recordedById: 't1'),
      HifzRecord(id: 'hz5', studentId: 's3', date: at(-2, 6), kind: HifzKind.sabaq, surah: 79, fromAyah: 27, toAyah: 46, grade: HifzGrade.repeat, mistakes: 7, recordedById: 't1'),
      HifzRecord(id: 'hz6', studentId: 's3', date: at(-1, 6), kind: HifzKind.sabaq, surah: 79, fromAyah: 27, toAyah: 46, grade: HifzGrade.good, mistakes: 1, recordedById: 't1'),
      HifzRecord(id: 'hz7', studentId: 's3', date: at(-1, 6, 30), kind: HifzKind.manzil, surah: 1, fromAyah: 1, toAyah: 7, grade: HifzGrade.excellent, recordedById: 't1'),
      for (final (i, surah) in [114, 113, 112, 111, 110, 109, 108].indexed)
        HifzRecord(id: 'hzs$i', studentId: 's1', date: at(-14 + i, 6), kind: HifzKind.sabaq, surah: surah, fromAyah: 1, toAyah: ayahCounts[surah - 1], grade: HifzGrade.good, recordedById: 't1'),
    ]);

    s.admissions.add(AdmissionRequest(id: 'ad1', name: 'আয়েশা (নমুনা)', phone: '01600000009', courseId: 'alema', gender: BatchGender.sisters, requestedAt: at(-1, 15)));
  }
}
