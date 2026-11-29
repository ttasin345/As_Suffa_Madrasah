/// Core data types for the madrasah LMS.
///
/// These mirror Moodle's main ideas (course, section, activity, grade),
/// renamed for the madrasah: a course has semesters, a semester has lessons,
/// and students are grouped into batches (separate for brothers and sisters).
library;

enum UserRole { student, teacher, admin }

enum BatchGender { brothers, sisters }

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.batchIds = const [],
    this.email,
  });

  final String id;
  final String name;
  final String phone;
  final UserRole role;

  /// Email they can sign in with (by code or Google), if the office gave one.
  final String? email;

  /// Batches the student studies in, or the teacher teaches.
  final List<String> batchIds;
}

class Course {
  const Course({
    required this.id,
    required this.title,
    required this.description,
    required this.semesters,
    this.admissionFee,
    this.monthlyFee,
  });

  final String id;
  final String title;
  final String description;
  final List<Semester> semesters;
  final int? admissionFee;
  final int? monthlyFee;
}

class Semester {
  const Semester({this.id = '', required this.title, required this.lessons});

  final String id;
  final String title;
  final List<Lesson> lessons;
}

class Lesson {
  Lesson({
    required this.id,
    required this.title,
    this.recordingUrl,
    this.notesUrl,
  });

  final String id;
  final String title;

  /// File names in Cloudflare R2 (not full links; the app asks for a
  /// short-lived link when someone opens the file).
  String? recordingUrl;
  String? notesUrl;
}

class Batch {
  const Batch({
    required this.id,
    required this.name,
    required this.courseId,
    required this.gender,
    required this.teacherId,
  });

  final String id;
  final String name;
  final String courseId;
  final BatchGender gender;
  final String teacherId;
}

class ClassSession {
  ClassSession({
    required this.id,
    required this.batchId,
    required this.title,
    required this.start,
    required this.duration,
    required this.meetingUrl,
  });

  final String id;
  final String batchId;
  final String title;
  final DateTime start;
  final Duration duration;
  String meetingUrl;
}

enum HomeworkKind { recitation, written }

class Homework {
  Homework({
    required this.id,
    required this.batchId,
    required this.title,
    required this.instructions,
    required this.kind,
    required this.due,
    this.maxMarks = 10,
  });

  final String id;
  final String batchId;
  final String title;
  final String instructions;
  final HomeworkKind kind;
  final DateTime due;
  final int maxMarks;
}

class Submission {
  Submission({
    required this.homeworkId,
    required this.studentId,
    required this.submittedAt,
    required this.content,
    this.marks,
    this.feedback,
  });

  final String homeworkId;
  final String studentId;
  final DateTime submittedAt;

  /// Text answer, or a file name for a recitation recording.
  final String content;
  int? marks;
  String? feedback;

  bool get isGraded => marks != null;
}

class Quiz {
  const Quiz({
    required this.id,
    required this.batchId,
    required this.title,
    required this.questions,
  });

  final String id;
  final String batchId;
  final String title;
  final List<QuizQuestion> questions;
}

class QuizQuestion {
  const QuizQuestion({
    required this.question,
    required this.options,
    this.correctIndex,
  });

  final String question;
  final List<String> options;

  /// Known to teachers and in demo mode; hidden from students when online
  /// (the server marks the quiz).
  final int? correctIndex;
}

class QuizAttempt {
  const QuizAttempt({
    required this.quizId,
    required this.studentId,
    required this.score,
    required this.total,
  });

  final String quizId;
  final String studentId;
  final int score;
  final int total;
}

class Announcement {
  const Announcement({
    required this.id,
    required this.batchId,
    required this.title,
    required this.body,
    required this.postedAt,
    required this.authorName,
  });

  final String id;

  /// Null means it goes to everyone.
  final String? batchId;
  final String title;
  final String body;
  final DateTime postedAt;
  final String authorName;
}

class Message {
  const Message({
    required this.fromId,
    required this.toId,
    required this.text,
    required this.sentAt,
  });

  final String fromId;
  final String toId;
  final String text;
  final DateTime sentAt;
}

/// [cash] is only written by the office, for a fee paid in person.
enum PaymentMethod { bkash, nagad, rocket, cash }

/// The ways a student can report a payment from the app.
const mobilePaymentMethods = [PaymentMethod.bkash, PaymentMethod.nagad, PaymentMethod.rocket];

enum PaymentStatus { pending, confirmed, rejected }

class FeePayment {
  FeePayment({
    required this.id,
    required this.studentId,
    required this.month,
    required this.amount,
    required this.method,
    required this.transactionId,
    this.status = PaymentStatus.pending,
  });

  final String id;
  final String studentId;

  /// For example "নভেম্বর ২০২৬" or "ভর্তি ফি".
  final String month;
  final int amount;
  final PaymentMethod method;
  final String transactionId;
  PaymentStatus status;
}

enum AdmissionStatus { pending, approved, rejected }

class AdmissionRequest {
  AdmissionRequest({
    required this.id,
    required this.name,
    required this.phone,
    required this.courseId,
    required this.gender,
    required this.requestedAt,
    this.status = AdmissionStatus.pending,
    this.email,
  });

  final String id;
  final String name;
  final String phone;

  /// Optional: lets the student sign in by email or Google once approved.
  final String? email;
  final String courseId;
  final BatchGender gender;
  final DateTime requestedAt;
  AdmissionStatus status;
}

/// A phone number the office has allowed to sign in (teachers, the office,
/// and approved students who have not signed in yet).
class AllowedPerson {
  const AllowedPerson({required this.phone, required this.name, required this.role, this.batchId, this.email});

  final String phone;

  /// Optional: they can also sign in with this email (code or Google).
  final String? email;
  final String name;
  final UserRole role;

  /// For a student: the batch they join when they first sign in.
  final String? batchId;
}

/// Hifz (memorisation) work: a new portion, recent revision, or old revision.
enum HifzKind { sabaq, sabqi, manzil }

enum HifzGrade { excellent, good, fair, repeat }

/// One recitation a teacher heard from a student on a day.
class HifzRecord {
  const HifzRecord({
    required this.id,
    required this.studentId,
    required this.date,
    required this.kind,
    required this.surah,
    required this.fromAyah,
    required this.toAyah,
    required this.grade,
    this.mistakes = 0,
    this.note = '',
    this.recordedById,
  });

  final String id;
  final String studentId;
  final DateTime date;
  final HifzKind kind;

  /// 1 to 114.
  final int surah;
  final int fromAyah;
  final int toAyah;
  final HifzGrade grade;
  final int mistakes;
  final String note;
  final String? recordedById;

  int get ayahCount => toAyah - fromAyah + 1;

  /// A new portion that the teacher accepted counts as memorised.
  bool get countsAsMemorised => kind == HifzKind.sabaq && grade != HifzGrade.repeat;
}
