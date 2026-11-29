import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../widgets/common.dart';

/// Schedule a live class for a batch (teachers and office).
class NewClassScreen extends StatefulWidget {
  const NewClassScreen({super.key, required this.batches});
  final List<Batch> batches;

  @override
  State<NewClassScreen> createState() => _NewClassScreenState();
}

class _NewClassScreenState extends State<NewClassScreen> {
  final _title = TextEditingController();
  final _link = TextEditingController();
  late String? _batchId = widget.batches.isEmpty ? null : widget.batches.first.id;
  DateTime _date = DateTime.now();
  TimeOfDay _time = const TimeOfDay(hour: 21, minute: 0);
  int _minutes = 60;
  int _repeatWeeks = 1;

  @override
  void dispose() {
    _title.dispose();
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন ক্লাস')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _batchId,
            decoration: const InputDecoration(labelText: 'ব্যাচ', border: OutlineInputBorder()),
            items: [for (final b in widget.batches) DropdownMenuItem(value: b.id, child: Text(b.name))],
            onChanged: (v) => setState(() => _batchId = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'বিষয় (যেমন: মাখরাজ অনুশীলন)', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _link, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Zoom / Google Meet লিংক', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(bnDate(_date)),
            subtitle: const Text('তারিখ'),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (d != null) setState(() => _date = d);
            },
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: Text(bnTime(DateTime(2000, 1, 1, _time.hour, _time.minute))),
            subtitle: const Text('সময়'),
            onTap: () async {
              final t = await showTimePicker(context: context, initialTime: _time);
              if (t != null) setState(() => _time = t);
            },
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: _minutes,
            decoration: const InputDecoration(labelText: 'সময়কাল', border: OutlineInputBorder()),
            items: [for (final m in [30, 45, 60, 90, 120]) DropdownMenuItem(value: m, child: Text('${bn(m)} মিনিট'))],
            onChanged: (v) => setState(() => _minutes = v!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: _repeatWeeks,
            decoration: const InputDecoration(labelText: 'প্রতি সপ্তাহে একই সময়ে', border: OutlineInputBorder()),
            items: [
              for (final w in [1, 4, 8, 12, 24])
                DropdownMenuItem(value: w, child: Text(w == 1 ? 'শুধু একবার' : '${bn(w)} সপ্তাহ')),
            ],
            onChanged: (v) => setState(() => _repeatWeeks = v!),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: state.loading
                ? null
                : () async {
                    if (_batchId == null || _title.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ব্যাচ ও বিষয় দিন')));
                      return;
                    }
                    final first = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
                    for (var w = 0; w < _repeatWeeks; w++) {
                      final ok = await state.addClassSession(
                        batchId: _batchId!,
                        title: _title.text.trim(),
                        start: first.add(Duration(days: 7 * w)),
                        minutes: _minutes,
                        meetingUrl: _link.text.trim(),
                      );
                      if (!ok) return;
                    }
                    if (context.mounted) Navigator.of(context).pop();
                  },
            child: const Text('ক্লাস যোগ করুন'),
          ),
        ],
      ),
    );
  }
}

/// Build a multiple-choice quiz (teachers and office).
class NewQuizScreen extends StatefulWidget {
  const NewQuizScreen({super.key, required this.batches});
  final List<Batch> batches;

  @override
  State<NewQuizScreen> createState() => _NewQuizScreenState();
}

class _DraftQuestion {
  final question = TextEditingController();
  final options = [TextEditingController(), TextEditingController()];
  int correct = 0;

  void dispose() {
    question.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

class _NewQuizScreenState extends State<NewQuizScreen> {
  final _title = TextEditingController();
  final _questions = [_DraftQuestion()];
  late String? _batchId = widget.batches.isEmpty ? null : widget.batches.first.id;

  @override
  void dispose() {
    _title.dispose();
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.of(context);
    final questions = <QuizQuestion>[];
    for (final q in _questions) {
      final options = [for (final o in q.options) o.text.trim()];
      if (q.question.text.trim().isEmpty || options.any((o) => o.isEmpty)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সব প্রশ্ন ও উত্তর পূরণ করুন')));
        return;
      }
      questions.add(QuizQuestion(question: q.question.text.trim(), options: options, correctIndex: q.correct));
    }
    if (_batchId == null || _title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ব্যাচ ও শিরোনাম দিন')));
      return;
    }
    if (await state.addQuiz(_batchId!, _title.text.trim(), questions) && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন কুইজ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _batchId,
            decoration: const InputDecoration(labelText: 'ব্যাচ', border: OutlineInputBorder()),
            items: [for (final b in widget.batches) DropdownMenuItem(value: b.id, child: Text(b.name))],
            onChanged: (v) => setState(() => _batchId = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'কুইজের শিরোনাম', border: OutlineInputBorder())),
          for (var i = 0; i < _questions.length; i++)
            Card(
              margin: const EdgeInsets.only(top: 16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Row(children: [
                    Text('প্রশ্ন ${bn(i + 1)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const Spacer(),
                    if (_questions.length > 1)
                      IconButton(
                        tooltip: 'মুছুন',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => setState(() => _questions.removeAt(i).dispose()),
                      ),
                  ]),
                  TextField(controller: _questions[i].question, decoration: const InputDecoration(labelText: 'প্রশ্ন')),
                  const SizedBox(height: 8),
                  const Align(alignment: Alignment.centerLeft, child: Text('সঠিক উত্তরের পাশে টিক দিন')),
                  RadioGroup<int>(
                    groupValue: _questions[i].correct,
                    onChanged: (v) => setState(() => _questions[i].correct = v!),
                    child: Column(children: [
                      for (var o = 0; o < _questions[i].options.length; o++)
                        Row(children: [
                          Radio<int>(value: o),
                          Expanded(child: TextField(controller: _questions[i].options[o], decoration: InputDecoration(hintText: 'উত্তর ${bn(o + 1)}'))),
                        ]),
                    ]),
                  ),
                  if (_questions[i].options.length < 5)
                    TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('আরেকটি উত্তর'),
                      onPressed: () => setState(() => _questions[i].options.add(TextEditingController())),
                    ),
                ]),
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('আরেকটি প্রশ্ন'),
            onPressed: () => setState(() => _questions.add(_DraftQuestion())),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _save, child: const Text('কুইজ প্রকাশ করুন')),
        ],
      ),
    );
  }
}

/// Lessons of the courses a teacher teaches, with recording / PDF upload.
class LessonsManager extends StatelessWidget {
  const LessonsManager({super.key, required this.courseIds});
  final List<String> courseIds;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final courses = state.courses.where((c) => courseIds.contains(c.id)).toList();
    if (courses.isEmpty) return const EmptyNote('আপনার কোনো কোর্স নেই');
    return ListView(
      children: [
        for (final c in courses) ...[
          SectionTitle(c.title),
          for (final sem in c.semesters)
            ExpansionTile(
              title: Text(sem.title),
              subtitle: Text('${bn(sem.lessons.length)}টি পাঠ'),
              children: [
                for (final l in sem.lessons) _LessonRow(lesson: l),
                ListTile(
                  leading: const Icon(Icons.add),
                  title: const Text('নতুন পাঠ যোগ করুন'),
                  onTap: () => _addLesson(context, sem),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Future<void> _addLesson(BuildContext context, Semester sem) async {
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('নতুন পাঠ'),
        content: TextField(controller: controller, decoration: const InputDecoration(labelText: 'পাঠের নাম')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('যোগ করুন')),
        ],
      ),
    );
    controller.dispose();
    if (title != null && title.isNotEmpty && context.mounted) {
      await AppScope.of(context).addLesson(sem, title);
    }
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson});
  final Lesson lesson;

  Future<void> _upload(BuildContext context, {required bool isRecording}) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: isRecording ? ['mp4', 'webm', 'mov', 'm4a', 'mp3'] : ['pdf'],
    );
    if (picked.isEmpty || !context.mounted) return;
    final file = picked.single;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    final ok = await AppScope.of(context)
        .uploadLessonFile(lesson, isRecording: isRecording, fileName: file.name, bytes: bytes);
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('আপলোড হয়েছে')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = AppScope.of(context).loading;
    return ListTile(
      leading: const Icon(Icons.play_lesson_outlined),
      title: Text(lesson.title),
      subtitle: Wrap(spacing: 8, runSpacing: 4, children: [
        ActionChip(
          avatar: Icon(lesson.recordingUrl == null ? Icons.upload : Icons.check_circle, size: 18),
          label: Text(lesson.recordingUrl == null ? 'রেকর্ডিং আপলোড' : 'রেকর্ডিং বদলান'),
          onPressed: busy ? null : () => _upload(context, isRecording: true),
        ),
        ActionChip(
          avatar: Icon(lesson.notesUrl == null ? Icons.upload : Icons.check_circle, size: 18),
          label: Text(lesson.notesUrl == null ? 'পিডিএফ আপলোড' : 'পিডিএফ বদলান'),
          onPressed: busy ? null : () => _upload(context, isRecording: false),
        ),
      ]),
    );
  }
}
