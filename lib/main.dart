import 'package:material_ui/material_ui.dart';

import 'data/app_state.dart';
import 'models/models.dart';
import 'screens/admin/admin_home.dart';
import 'screens/login_screen.dart';
import 'screens/student/student_home.dart';
import 'screens/teacher/teacher_home.dart';
import 'widgets/common.dart';

void main() {
  runApp(AssuffahApp(state: AppState()));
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
        title: 'আস-সুফফাহ অনলাইন মাদ্রাসা',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: brandGreen),
          useMaterial3: true,
        ),
        home: const _RoleRouter(),
      ),
    );
  }
}

/// Shows the sign-in screen, or the home screen for the signed-in role.
class _RoleRouter extends StatelessWidget {
  const _RoleRouter();

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).currentUser;
    if (user == null) return const LoginScreen();
    return switch (user.role) {
      UserRole.student => const StudentHome(),
      UserRole.teacher => const TeacherHome(),
      UserRole.admin => const AdminHome(),
    };
  }
}
