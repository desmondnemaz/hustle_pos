import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Configuration for connecting HustlePOS to your Supabase project.
///
/// Pass `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
/// at build/run time, or set the fallback values below.
abstract final class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://uacvpskvlrfoywdsgvob.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVhY3Zwc2t2bHJmb3l3ZHNndm9iIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTg0NzA1MTUsImV4cCI6MjExNDA0NjUxNX0.jKqO9bu0LrywZY3VFkbKDVsHMNIS2DXEvP_G1h533_Y',
  );

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}

/// Manages optional Supabase initialization, authentication, and admin checks.
class SupabaseService {
  SupabaseService._();

  static final SupabaseService instance = SupabaseService._();

  bool _initialized = false;

  bool get isReady => _initialized && SupabaseConfig.isConfigured;

  SupabaseClient get client => Supabase.instance.client;

  User? get currentUser => isReady ? client.auth.currentUser : null;

  /// Initializes Supabase if credentials are configured. Safe to call on
  /// startup; never blocks or throws in offline-only mode.
  Future<void> initializeIfConfigured() async {
    if (_initialized || !SupabaseConfig.isConfigured) return;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        anonKey: SupabaseConfig.anonKey,
      );
      _initialized = true;
    } catch (e) {
      debugPrint('Supabase initialization skipped: $e');
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signUp({
    required String email,
    required String password,
  }) async {
    await client.auth.signUp(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() async {
    if (!isReady) return;
    await client.auth.signOut();
  }

  Future<void> resetPassword(String email) async {
    await client.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> completePasswordResetWithCode({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await client.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: OtpType.recovery,
    );
    await client.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  Future<bool> isPlatformAdmin() async {
    final user = currentUser;
    if (!isReady || user == null) return false;
    try {
      final rows = await client
          .from('platform_admins')
          .select('user_id')
          .eq('user_id', user.id)
          .limit(1);
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
