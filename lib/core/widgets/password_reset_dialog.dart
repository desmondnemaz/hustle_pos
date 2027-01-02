import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';

/// Cross-platform 6-digit email OTP password reset dialog with a fallback
/// option to contact the platform admin if the user lost email access.
class PasswordResetDialog extends StatefulWidget {
  const PasswordResetDialog({
    super.key,
    this.initialEmail = '',
    this.useAdminClient = false,
  });

  final String initialEmail;
  final bool useAdminClient;

  static const String supportEmail = 'desmondnemaunga@gmail.com';

  static Future<bool> show(
    BuildContext context, {
    String initialEmail = '',
    bool useAdminClient = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => PasswordResetDialog(
        initialEmail: initialEmail,
        useAdminClient: useAdminClient,
      ),
    );
    return result ?? false;
  }

  @override
  State<PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<PasswordResetDialog> {
  late final TextEditingController _emailCtrl;
  final _codeCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _codeSent = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _emailCtrl.text.trim();
    if (!SupabaseService.isValidEmail(email)) {
      setState(
        () => _error = 'Enter a valid email address (e.g. name@example.com).',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.useAdminClient) {
        await SupabaseService.instance.adminResetPassword(email);
      } else {
        await SupabaseService.instance.resetPassword(email);
      }
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = SupabaseService.friendlyError(e);
      });
    }
  }

  Future<void> _verifyAndUpdate() async {
    final email = _emailCtrl.text.trim();
    final code = _codeCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;

    if (code.length < 6) {
      setState(() => _error = 'Enter the 6-digit code sent to your email.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'New password must be at least 6 characters.');
      return;
    }
    if (password != confirm) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SupabaseService.instance.completePasswordResetWithCode(
        email: email,
        code: code,
        newPassword: password,
        useAdminClient: widget.useAdminClient,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      PosFeedback.showSuccess(
        context,
        'Password updated! You are now signed in.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = SupabaseService.friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return AlertDialog(
      title: Text(
        'Reset Password',
        style: theme.textTheme.titleLarge,
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                PosErrorBanner(message: _error!),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text(
                _codeSent
                    ? 'Enter the 6-digit recovery code sent to ${_emailCtrl.text.trim()} and choose a new password.'
                    : 'Enter your account email to receive a 6-digit password reset code.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _emailCtrl,
                enabled: !_codeSent && !_busy,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              if (_codeSent) ...[
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _codeCtrl,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(
                    labelText: '6-Digit Recovery Code',
                    prefixIcon: Icon(Icons.pin_outlined),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _passwordCtrl,
                  enabled: !_busy,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _confirmCtrl,
                  enabled: !_busy,
                  obscureText: _obscure,
                  decoration: const InputDecoration(
                    labelText: 'Confirm New Password',
                    prefixIcon: Icon(Icons.lock_reset_outlined),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: posColors.infoContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lost access to your email?',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: posColors.info,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Contact Codegraspers Technologies (${PasswordResetDialog.supportEmail}) for manual account recovery.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: posColors.info,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(
                            text: PasswordResetDialog.supportEmail,
                          ),
                        );
                        if (!context.mounted) return;
                        PosFeedback.showSuccess(
                          context,
                          'Support email copied.',
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy Admin Email'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          style: AppTheme.cancelButtonStyle(context),
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy
              ? null
              : (_codeSent ? _verifyAndUpdate : _sendCode),
          child: Text(
            _busy
                ? 'Please wait...'
                : (_codeSent ? 'Reset Password' : 'Send Code'),
          ),
        ),
      ],
    );
  }
}
