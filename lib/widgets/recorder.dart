import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'common.dart';

/// Records a Quran recitation from the microphone, lets the student listen
/// back, and hands the audio to [onRecorded].
class RecitationRecorder extends StatefulWidget {
  const RecitationRecorder({super.key, required this.onRecorded});

  /// Called with the recording, or null when it is thrown away.
  final ValueChanged<Uint8List?> onRecorded;

  @override
  State<RecitationRecorder> createState() => _RecitationRecorderState();
}

class _RecitationRecorderState extends State<RecitationRecorder> {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  bool _recording = false;
  bool _playing = false;
  String? _path;
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('মাইক্রোফোন ব্যবহারের অনুমতি দিন'),
        ));
      }
      return;
    }
    final path = kIsWeb
        ? ''
        : '${(await getTemporaryDirectory()).path}/recitation_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000), path: path);
    widget.onRecorded(null);
    setState(() {
      _recording = true;
      _path = null;
      _elapsed = Duration.zero;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
  }

  Future<void> _stop() async {
    _timer?.cancel();
    final path = await _recorder.stop();
    setState(() {
      _recording = false;
      _path = path;
    });
    if (path != null) widget.onRecorded(await XFile(path).readAsBytes());
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _player.stop();
      setState(() => _playing = false);
      return;
    }
    final path = _path!;
    await _player.play(kIsWeb ? UrlSource(path) : DeviceFileSource(path));
    setState(() => _playing = true);
  }

  String get _clock =>
      '${bn(_elapsed.inMinutes)}:${bn((_elapsed.inSeconds % 60).toString().padLeft(2, '0'))}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Icon(_recording ? Icons.mic : Icons.mic_none,
              size: 48, color: _recording ? Colors.red : scheme.primary),
          const SizedBox(height: 8),
          Text(_recording ? 'রেকর্ড হচ্ছে... $_clock' : _path == null ? 'তিলাওয়াত রেকর্ড করুন' : 'রেকর্ড তৈরি হয়েছে ($_clock)'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
            FilledButton.icon(
              icon: Icon(_recording ? Icons.stop : Icons.fiber_manual_record),
              label: Text(_recording ? 'থামান' : _path == null ? 'শুরু করুন' : 'আবার রেকর্ড করুন'),
              onPressed: _recording ? _stop : _start,
            ),
            if (_path != null && !_recording)
              OutlinedButton.icon(
                icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
                label: Text(_playing ? 'থামান' : 'শুনে দেখুন'),
                onPressed: _togglePlay,
              ),
          ]),
        ]),
      ),
    );
  }
}

/// A small play/stop button for a recording stored online.
class RemoteAudioButton extends StatefulWidget {
  const RemoteAudioButton({super.key, required this.resolveUrl});

  /// Gets a fresh link to the audio (links expire), or null if unavailable.
  final Future<String?> Function() resolveUrl;

  @override
  State<RemoteAudioButton> createState() => _RemoteAudioButtonState();
}

class _RemoteAudioButtonState extends State<RemoteAudioButton> {
  final _player = AudioPlayer();
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
        label: Text(_playing ? 'থামান' : 'তিলাওয়াত শুনুন'),
        onPressed: () async {
          if (_playing) {
            await _player.stop();
            setState(() => _playing = false);
            return;
          }
          final url = await widget.resolveUrl();
          if (url == null) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ডেমোতে অডিও চালানো যায় না')));
            }
            return;
          }
          await _player.play(UrlSource(url));
          if (mounted) setState(() => _playing = true);
        },
      );
}
