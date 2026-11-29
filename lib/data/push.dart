import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// Phone notifications that arrive even when the app is closed (Firebase
/// Cloud Messaging, free).
///
/// The app only has to tell the server "this phone belongs to this person".
/// The database then queues a notification whenever something happens (a new
/// notice, a message, marks, a class about to start), and the `push` Edge
/// Function hands it to Firebase, which wakes the phone. While the app is
/// open, the in-app bell and pop-up already show the news, so nothing extra
/// is shown then.
///
/// Until the Firebase settings in [Config] are filled in, this does nothing.
class PushNotifications {
  PushNotifications._(this._messaging);

  final FirebaseMessaging _messaging;
  StreamSubscription<String>? _refresh;
  String? _token;

  /// Starts Firebase, or returns null on platforms without push (web,
  /// desktop) or before Firebase is set up.
  static Future<PushNotifications?> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final options = Config.firebaseOptions;
    if (options == null) return null;
    try {
      await Firebase.initializeApp(options: options);
      return PushNotifications._(FirebaseMessaging.instance);
    } catch (e) {
      debugPrint('Push notifications are off: $e');
      return null;
    }
  }

  /// Asks for permission (Android 13 and newer show a prompt), then saves
  /// this phone's address for the signed-in person. Safe to call again.
  Future<void> register(SupabaseClient client) async {
    try {
      final settings = await _messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      // The classic device token: Firebase's server API sends to it directly.
      // ignore: deprecated_member_use
      final token = await _messaging.getToken();
      if (token != null) await _save(client, token);
      // ignore: deprecated_member_use
      _refresh ??= _messaging.onTokenRefresh.listen((t) => _save(client, t));
    } catch (e) {
      debugPrint('Could not register for push notifications: $e');
    }
  }

  /// Stops notifications for the person signing out on this phone. Call it
  /// before signing out, while the server still knows who they are.
  Future<void> unregister(SupabaseClient client) async {
    await _refresh?.cancel();
    _refresh = null;
    final token = _token;
    _token = null;
    if (token == null) return;
    try {
      await client.rpc('unregister_push_token', params: {'push_token': token});
    } catch (e) {
      debugPrint('Could not remove push token: $e');
    }
  }

  Future<void> _save(SupabaseClient client, String token) async {
    if (client.auth.currentUser == null) return;
    await client.rpc('register_push_token', params: {'push_token': token, 'device': 'android'});
    _token = token;
  }
}
