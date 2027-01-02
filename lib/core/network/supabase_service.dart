import 'dart:io';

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
  SupabaseClient? _adminClient;

  bool get isReady => _initialized && SupabaseConfig.isConfigured;

  SupabaseClient get client => Supabase.instance.client;

  /// Isolated Supabase client for Admin Portal so admin login/logout never
  /// overwrites or signs out the active Shop Owner session.
  SupabaseClient get adminClient => _adminClient ??= SupabaseClient(
        SupabaseConfig.url,
        SupabaseConfig.anonKey,
      );

  User? get currentUser => isReady ? client.auth.currentUser : null;

  User? get currentAdminUser => isReady ? adminClient.auth.currentUser : null;

  /// Initializes Supabase if credentials are configured. Safe to call on
  /// startup; never blocks or throws in offline-only mode.
  Future<void> initializeIfConfigured() async {
    if (_initialized || !SupabaseConfig.isConfigured) return;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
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
    bool useAdminClient = false,
  }) async {
    final target = useAdminClient ? adminClient : client;
    await target.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: OtpType.recovery,
    );
    await target.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  Future<void> adminSignIn({
    required String email,
    required String password,
  }) async {
    await adminClient.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> adminSignUp({
    required String email,
    required String password,
  }) async {
    await adminClient.auth.signUp(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> adminSignOut() async {
    if (!isReady) return;
    await adminClient.auth.signOut();
  }

  Future<void> adminResetPassword(String email) async {
    await adminClient.auth.resetPasswordForEmail(email.trim());
  }

  Future<bool> isAdminSessionAuthorized() async {
    final user = currentAdminUser;
    if (!isReady || user == null) return false;
    try {
      final rows = await adminClient
          .from('platform_admins')
          .select('user_id')
          .eq('user_id', user.id)
          .limit(1);
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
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

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _e164Regex = RegExp(r'^\+[1-9]\d{6,14}$');
  static final RegExp _localOrPrefixPhoneRegex = RegExp(r'^\d{7,17}$');

  static bool isValidEmail(String email) =>
      _emailRegex.hasMatch(email.trim());

  /// Validates local numbers (`077...`, `00263...`) and international E.164
  /// numbers (`+263 77 123 4567`, `+1 (415) 555-2671`, `+44 7911 123456`).
  static bool isValidPhone(String phone) {
    final compact = phone.trim().replaceAll(RegExp(r'[\s\-\(\)\.]'), '');
    if (compact.startsWith('+')) {
      return _e164Regex.hasMatch(compact);
    }
    return _localOrPrefixPhoneRegex.hasMatch(compact);
  }

  /// Converts raw Supabase, Storage, and network exceptions into specific,
  /// user-friendly error messages.
  static String friendlyError(Object error) {
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      final code = (error.code ?? '').toLowerCase();
      if (code == 'invalid_credentials' ||
          msg.contains('invalid login credentials')) {
        return 'Incorrect email or password. Please check and try again.';
      }
      if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
        return 'Please verify your email address from your inbox before signing in.';
      }
      if (code == 'user_already_exists' || msg.contains('already registered')) {
        return 'An account with this email already exists. Try signing in instead.';
      }
      if (code == 'weak_password' || msg.contains('password should be')) {
        return 'Password is too weak. Use at least 6 characters.';
      }
      if (code.contains('rate_limit') || msg.contains('rate limit')) {
        return 'Too many attempts. Please wait a minute and try again.';
      }
      if (code == 'otp_expired' ||
          msg.contains('expired') ||
          msg.contains('invalid') && msg.contains('token')) {
        return 'Recovery code is invalid or expired. Request a new 6-digit code.';
      }
      return error.message;
    }

    if (error is PostgrestException) {
      final msg = error.message.toLowerCase();
      final code = (error.code ?? '').toUpperCase();
      if (code == 'PGRST204' || msg.contains('does not exist')) {
        return 'Cloud database schema needs updating. Run the latest schema.sql in Supabase SQL Editor.';
      }
      if (code == 'PGRST202' || msg.contains('delete_my_account')) {
        return 'Account deletion is not enabled on the server yet. Run the latest schema.sql in Supabase.';
      }
      if (code == '42501' || msg.contains('row-level security')) {
        return 'Permission denied for this account.';
      }
      return error.message;
    }

    if (error is StorageException) {
      return error.message;
    }

    if (error is SocketException ||
        error.toString().contains('Failed host lookup') ||
        error.toString().contains('SocketException')) {
      return 'No internet connection. Check your Wi-Fi or mobile data and try again.';
    }

    if (error is StateError) {
      return error.message;
    }

    return error.toString().replaceFirst('Exception: ', '');
  }
}
