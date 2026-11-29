import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data/activity.dart';
import 'data/app_state.dart';
import 'data/backend.dart';
import 'data/push.dart';
import 'models/models.dart';
import 'screens/admin/admin_home.dart';
import 'screens/login_screen.dart';
import 'screens/student/student_home.dart';
import 'screens/teacher/teacher_home.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Backend? backend;
  if (Config.hasBackend) {
    await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseAnonKey);
    backend = Backend(Supabase.instance.client, push: await PushNotifications.start());
  }
  final state = AppState(backend: backend, seenStore: backend == null ? null : await PrefsSeenStore.open());
  runApp(AssuffahApp(state: state));
  await state.start();
}

class AssuffahApp extends StatelessWidget {
  const AssuffahApp({super.key, required this.state});
  final AppState state;

  static const brandGreen = Color(0xFF0F6B4F);

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: state.studentApp ? 'আস-সুফফাহ শিক্ষার্থী' : 'আস-সুফফাহ অনলাইন মাদ্রাসা',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messenger,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: brandGreen),
          useMaterial3: true,
        ),
        builder: (context, child) => _StatusOverlay(child: child!),
        home: const _RoleRouter(),
      ),
    );
  }
}

final _messenger = GlobalKey<ScaffoldMessengerState>();

/// Shows a thin progress bar while the server is busy, and any error as a message.
class _StatusOverlay extends StatelessWidget {
  const _StatusOverlay({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final error = state.error;
    final news = state.news;
    if (news != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (state.news == null) return;
        state.clearNews();
        _messenger.currentState?.showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Row(children: [
            const Icon(Icons.notifications_active, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(child: Text(news)),
          ]),
        ));
      });
    }
    if (error != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (state.error == null) return;
        state.clearError();
        _messenger.currentState?.showSnackBar(SnackBar(content: Text(error)));
      });
    }
    return Stack(children: [
      child,
      if (state.loading)
        const Positioned(top: 0, left: 0, right: 0, child: SafeArea(child: LinearProgressIndicator(minHeight: 3))),
    ]);
  }
}

/// Shows the sign-in screen, or the home screen for the signed-in role.
class _RoleRouter extends StatelessWidget {
  const _RoleRouter();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.currentUser;
    if (user == null) return const LoginScreen();
    if (state.studentApp && user.role != UserRole.student) return const _StudentsOnly();
    return switch (user.role) {
      UserRole.student => const StudentHome(),
      UserRole.teacher => const TeacherHome(),
      UserRole.admin => const AdminHome(),
    };
  }
}

/// Shown in the students' app if a teacher or office account is still signed in.
class _StudentsOnly extends StatelessWidget {
  const _StudentsOnly();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.school_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              const Text(AppState.staffInStudentApp, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(onPressed: state.signOut, child: const Text('বের হোন')),
            ]),
          ),
        ),
      ),
    );
  }
}
