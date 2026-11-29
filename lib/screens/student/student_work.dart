import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/live.dart';
import '../../widgets/recorder.dart';

/// Homework and quizzes for the signed-in student.
class StudentWorkTab extends StatelessWidget {
  const StudentWorkTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final hw = state.homeworkFor(me);
    final quizzes = state.quizzesFor(me);

    return ListView(
      children: [
        const SectionTitle('বাড়ির কাজ'),
        if (hw.isEmpty) const EmptyNote('কোনো বাড়ির কাজ নেই'),
        for (final h in hw)
          Builder(builder: (context) {
            final sub = state.submissionOf(h.id, me.id);
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: ListTile(
                leading: Icon(h.kind == HomeworkKind.recitation ? Icons.mic_none : Icons.edit_note),
                title: Text(h.title),
                subtitle: Text('শেষ সময়: ${bnDateTime(h.due)}'),
                trailing: sub == null
                    ? h.due.isBefore(DateTime.now())
                        ? const StatusChip('সময় শেষ', color: Colors.red)
                        : const StatusChip('জমা বাকি', color: Colors.orange)
                    : sub.isGraded
                        ? StatusChip('নম্বর ${bn(sub.marks!)}/${bn(h.maxMarks)}')
                        : const StatusChip('জমা হয়েছে', color: Colors.blueGrey),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => HomeworkScreen(homework: h),
                )),
              ),
            );
          }),
        const SectionTitle('কুইজ'),
        if (quizzes.isEmpty) const EmptyNote('কোনো কুইজ নেই'),
        for (final q in quizzes)
          Builder(builder: (context) {
            final attempt = state.attemptOf(q.id, me.id);
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: ListTile(
                leading: const Icon(Icons.quiz_outlined),
                title: Text(q.title),
                subtitle: Text('${bn(q.questions.length)}টি প্রশ্ন'),
                trailing: attempt == null
                    ? const StatusChip('শুরু করুন', color: Colors.orange)
                    : StatusChip('নম্বর ${bn(attempt.score)}/${bn(attempt.total)}'),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => QuizScreen(quiz: q),
                )),
              ),
            );
          }),
        const SizedBox(height: 16),
      ],
    );
  }
}

class HomeworkScreen extends StatefulWidget {
  const HomeworkScreen({super.key, required this.homework});
  final Homework homework;

  @override
  State<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends State<HomeworkScreen> {
  final _answer = TextEditingController();
  Uint8List? _recording;

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final h = widget.homework;
    final sub = state.submissionOf(h.id, state.currentUser!.id);
    final isRecitation = h.kind == HomeworkKind.recitation;

    return Scaffold(
      appBar: AppBar(title: Text(h.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(h.instructions, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text('শেষ সময়: ${bnDateTime(h.due)} • পূর্ণ নম্বর ${bn(h.maxMarks)}'),
          if (sub == null && h.due.isBefore(DateTime.now()))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('জমার সময় শেষ হয়ে গেছে। এখন জমা দিলে উস্তাদ "দেরিতে জমা" দেখবেন।',
                  style: TextStyle(color: Colors.red.shade700)),
            ),
          const SizedBox(height: 24),
          if (sub != null) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text('জমা দিয়েছেন: ${bnDateTime(sub.submittedAt)}'),
                subtitle: Text(sub.isGraded
                    ? 'নম্বর: ${bn(sub.marks!)}/${bn(h.maxMarks)}${sub.feedback == null ? '' : '\nউস্তাদের মন্তব্য: ${sub.feedback}'}'
                    : 'উস্তাদ এখনো দেখেননি'),
              ),
            ),
            const SizedBox(height: 16),
          ],
          // Marked work is final: the database only takes a new answer before marking.
          if (sub == null || !sub.isGraded) ...[
            if (sub != null) ...[
              const Text('উস্তাদ দেখার আগে চাইলে আবার জমা দিতে পারেন:'),
              const SizedBox(height: 8),
            ],
            if (isRecitation) ...[
              RecitationRecorder(onRecorded: (bytes) => setState(() => _recording = bytes)),
            ] else
              TextField(
                controller: _answer,
                maxLines: 6,
                decoration: const InputDecoration(labelText: 'আপনার উত্তর', border: OutlineInputBorder()),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: state.loading
                  ? null
                  : () async {
                final answer = _answer.text.trim();
                if (isRecitation ? _recording == null : answer.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(isRecitation ? 'আগে রেকর্ড করুন' : 'উত্তর লিখুন'),
                  ));
                  return;
                }
                final ok = isRecitation
                    ? await state.submitRecitation(h.id, _recording!)
                    : await state.submitHomework(h.id, answer);
                if (!ok || !context.mounted) return;
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('জমা হয়েছে, জাযাকাল্লাহ')));
              },
              child: const Text('জমা দিন'),
            ),
          ],
        ],
      ),
    );
  }
}

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key, required this.quiz});
  final Quiz quiz;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final Map<int, int> _answers = {};
  int? _score;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final q = widget.quiz;
    final state = AppScope.of(context);
    final done = state.attemptOf(q.id, state.currentUser!.id);
    if (_score == null && !_submitting && done != null) {
      // One attempt per quiz: show the result instead of letting it be taken again.
      return Scaffold(
        appBar: AppBar(title: Text(q.title)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.verified_outlined),
                title: Text('আপনার নম্বর: ${bn(done.score)}/${bn(done.total)}'),
                subtitle: const Text('আপনি এই কুইজটি দিয়েছেন। প্রতিটি কুইজ একবারই দেওয়া যায়।'),
              ),
            ),
            const SectionTitle('প্রশ্নগুলো'),
            for (var i = 0; i < q.questions.length; i++)
              ListTile(title: Text('${bn(i + 1)}. ${q.questions[i].question}')),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(q.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (var i = 0; i < q.questions.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${bn(i + 1)}. ${q.questions[i].question}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    RadioGroup<int>(
                      groupValue: _answers[i],
                      onChanged: (v) {
                        if (_score == null) setState(() => _answers[i] = v!);
                      },
                      child: Column(children: [
                        for (var o = 0; o < q.questions[i].options.length; o++)
                          RadioListTile<int>(
                            value: o,
                            title: Text(q.questions[i].options[o]),
                            secondary: _score == null || q.questions[i].correctIndex == null
                                ? null
                                : o == q.questions[i].correctIndex
                                    ? const Icon(Icons.check, color: Colors.green)
                                    : _answers[i] == o
                                        ? const Icon(Icons.close, color: Colors.red)
                                        : null,
                          ),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
          if (_score != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('আপনার নম্বর: ${bn(_score!)}/${bn(q.questions.length)}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
            )
          else
            FilledButton(
              onPressed: _submitting || _answers.length < q.questions.length
                  ? null
                  : () async {
                      setState(() => _submitting = true);
                      final score = await AppScope.of(context).submitQuiz(
                          q, [for (var i = 0; i < q.questions.length; i++) _answers[i]!]);
                      if (!context.mounted) return;
                      setState(() {
                        _submitting = false;
                        _score = score;
                      });
                      if (score == null) return;
                      final total = q.questions.length;
                      await showCelebration(context,
                          emoji: score == total ? '🎯' : score * 2 >= total ? '🌟' : '💪',
                          title: 'আপনার নম্বর ${bn(score)}/${bn(total)}',
                          subtitle: score == total
                              ? 'সব উত্তর সঠিক!'
                              : score * 2 >= total
                                  ? 'ভালো হয়েছে, আরও চেষ্টা করুন'
                                  : 'হতাশ হবেন না, পাঠটি আবার দেখুন');
                    },
              child: const Text('জমা দিন'),
            ),
        ],
      ),
    );
  }
}

/// Marks from homework and quizzes, plus class attendance.
class StudentResultsTab extends StatelessWidget {
  const StudentResultsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final graded = state
        .homeworkFor(me)
        .map((h) => (h, state.submissionOf(h.id, me.id)))
        .where((p) => p.$2?.isGraded ?? false)
        .toList();
    final attempts = state.quizAttempts.where((a) => a.studentId == me.id).toList();

    final mySessions = state.sessions.where((s) => me.batchIds.contains(s.batchId));
    final taken = mySessions.where((s) => state.attendance.containsKey(s.id)).toList();
    final present = taken.where((s) => state.attendance[s.id]!.contains(me.id)).length;

    return ListView(
      children: [
        const SectionTitle('উপস্থিতি'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: ListTile(
            leading: const Icon(Icons.event_available_outlined),
            title: Text(taken.isEmpty
                ? 'এখনো হাজিরা নেওয়া হয়নি'
                : '${bn(taken.length)}টি ক্লাসের মধ্যে ${bn(present)}টিতে উপস্থিত'),
          ),
        ),
        const SectionTitle('বাড়ির কাজের নম্বর'),
        if (graded.isEmpty) const EmptyNote('এখনো কোনো নম্বর দেওয়া হয়নি'),
        for (final (h, s) in graded)
          ListTile(
            title: Text(h.title),
            subtitle: s!.feedback == null ? null : Text('মন্তব্য: ${s.feedback}'),
            trailing: Text('${bn(s.marks!)}/${bn(h.maxMarks)}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        const SectionTitle('কুইজের নম্বর'),
        if (attempts.isEmpty) const EmptyNote('এখনো কোনো কুইজ দেননি'),
        for (final a in attempts)
          ListTile(
            title: Text(state.quizzes.firstWhere((q) => q.id == a.quizId).title),
            trailing: Text('${bn(a.score)}/${bn(a.total)}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
      ],
    );
  }
}
