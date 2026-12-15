import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/settings_tiles.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/account_models.dart';
import '../providers/account_provider.dart';

/// Unified Settings screen shared by Customer Profile and Provider Profile.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isProcessing = false;

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _updateNotification(
    Future<void> Function() action,
    String label,
  ) async {
    try {
      await action();
      _showFeedback('$label updated');
    } catch (e) {
      _showFeedback('Unable to save $label right now.');
    }
  }

  Future<void> _showLanguageSheet(AppLanguageOption current) async {
    final chosen = await showModalBottomSheet<AppLanguageOption>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            16,
            AppSpacing.screenHorizontal,
            20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('App Language', style: AppTypography.sectionTitle()),
              const SizedBox(height: 10),
              SettingsSectionCard(
                children: [
                  for (final option in AppLanguageOption.values)
                    SettingsTile(
                      icon: Icons.language_rounded,
                      label: option.label,
                      trailing: Icon(
                        option == current
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 20,
                        color: option == current
                            ? AppColors.emerald
                            : AppColors.textMuted,
                      ),
                      onTap: () => Navigator.of(ctx).pop(option),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || chosen == current) return;
    try {
      await ref.read(appLanguageProvider.notifier).setLanguage(chosen);
      _showFeedback('Language set to ${chosen.label}');
    } catch (_) {
      _showFeedback('Saved locally; server sync will retry automatically.');
    }
  }

  Future<void> _showChangePasswordSheet() async {
    final hasExistingPassword =
        ref.read(authProvider.notifier).hasPasswordProvider;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ChangePasswordSheet(
        hasExistingPassword: hasExistingPassword,
        onSave: (currentPassword, newPassword) async {
          await ref.read(authProvider.notifier).changePassword(
                currentPassword: currentPassword,
                newPassword: newPassword,
              );
          _showFeedback('Password updated successfully');
        },
        onError: _showFeedback,
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Log Out', style: AppTypography.sectionTitle()),
        content: Text(
          'Are you sure you want to log out?',
          style: AppTypography.body(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: Text(
              'Cancel',
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: Text(
              'Logout',
              style: AppTypography.bodySmall(color: AppColors.danger)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || _isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      await ref.read(authProvider.notifier).logout();
      if (!mounted) return;
      context.go(AppRoutes.login);
    } catch (e) {
      _showFeedback('Unable to log out: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Delete Account',
          style: AppTypography.sectionTitle().copyWith(color: AppColors.danger),
        ),
        content: Text(
          'This will permanently remove your Rentiq profile, wishlist, and saved preferences. Active bookings must be settled first.',
          style: AppTypography.body(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: Text(
              'Cancel',
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: Text(
              'Continue',
              style: AppTypography.bodySmall(color: AppColors.danger)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;

    final auth = ref.read(authProvider);
    final hasPassword = ref.read(authProvider.notifier).hasPasswordProvider;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountIdentityDialog(
        email: auth.currentUser.email,
        hasPassword: hasPassword,
        onSendOtp: () =>
            ref.read(authProvider.notifier).sendOtp(email: auth.currentUser.email),
        onConfirmDelete: ({String? currentPassword, String? otpCode}) async {
          await ref.read(authProvider.notifier).deleteAccount(
                currentPassword: currentPassword,
                otpCode: otpCode,
              );
          if (!mounted) return;
          _showFeedback('Account deleted.');
          context.go(AppRoutes.login);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(notificationPreferencesProvider);
    final prefsNotifier = ref.read(notificationPreferencesProvider.notifier);
    final selectedLang = ref.watch(appLanguageProvider);
    final runtimeCfg =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final version = runtimeCfg.appVersion.isNotEmpty
        ? runtimeCfg.appVersion
        : AppConstants.appVersion;
    final role = ref.watch(authProvider.select((s) => s.currentUser.role));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                AppHeaderBar(
                  title: 'Settings',
                  onBack: () => popOrGoRoleProfile(context, role),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      8,
                      AppSpacing.screenHorizontal,
                      24,
                    ),
                    children: [
                      Text(
                        'Notifications',
                        style: AppTypography.cardTitle().copyWith(fontSize: 13.5),
                      ),
                      const SizedBox(height: 8),
                      SettingsSectionCard(
                        children: [
                          SettingsSwitchTile(
                            title: 'Return & Pickup Reminders',
                            subtitle:
                                'Alerts 24 hours before rental return slots.',
                            value: prefs.returnReminders,
                            onChanged: (v) => _updateNotification(
                              () => prefsNotifier.toggleReturnReminders(v),
                              'Return reminder alerts',
                            ),
                          ),
                          SettingsSwitchTile(
                            title: 'Order & Delivery Updates',
                            subtitle:
                                'Live dispatch, QC, and partner arrival alerts.',
                            value: prefs.deliveryUpdates,
                            onChanged: (v) => _updateNotification(
                              () => prefsNotifier.toggleDeliveryUpdates(v),
                              'Delivery update alerts',
                            ),
                          ),
                          SettingsSwitchTile(
                            title: 'Flash Sales & Top Deals',
                            subtitle:
                                'Price-drop alerts on wishlisted items.',
                            value: prefs.promotionalAlerts,
                            onChanged: (v) => _updateNotification(
                              () => prefsNotifier.togglePromotionalAlerts(v),
                              'Flash deal alerts',
                            ),
                          ),
                          SettingsSwitchTile(
                            title: 'SMS Status Alerts',
                            subtitle:
                                'Critical booking OTPs and deposit release SMS.',
                            value: prefs.smsUpdates,
                            onChanged: (v) => _updateNotification(
                              () => prefsNotifier.toggleSmsUpdates(v),
                              'SMS status alerts',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Preferences & Security',
                        style: AppTypography.cardTitle().copyWith(fontSize: 13.5),
                      ),
                      const SizedBox(height: 8),
                      SettingsSectionCard(
                        children: [
                          SettingsTile(
                            icon: Icons.language_rounded,
                            label: 'Language',
                            trailingValue: selectedLang.label,
                            onTap: () => _showLanguageSheet(selectedLang),
                          ),
                          SettingsTile(
                            icon: Icons.lock_outline_rounded,
                            label: 'Change Password',
                            onTap: _showChangePasswordSheet,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Support & Legal',
                        style: AppTypography.cardTitle().copyWith(fontSize: 13.5),
                      ),
                      const SizedBox(height: 8),
                      SettingsSectionCard(
                        children: [
                          SettingsTile(
                            icon: Icons.help_outline_rounded,
                            label: 'Help & Support',
                            onTap: () => context.push(AppRoutes.support),
                          ),
                          SettingsTile(
                            icon: Icons.privacy_tip_outlined,
                            label: 'Privacy Policy',
                            onTap: () => context.push('/legal/privacy'),
                          ),
                          SettingsTile(
                            icon: Icons.description_outlined,
                            label: 'Terms & Conditions',
                            onTap: () => context.push('/legal/terms'),
                          ),
                          SettingsTile(
                            icon: Icons.info_outline_rounded,
                            label: 'About ${AppStrings.appTitle}',
                            trailingValue: 'v$version',
                            onTap: () => context.push(AppRoutes.about),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SettingsSectionCard(
                        children: [
                          SettingsTile(
                            icon: Icons.logout_rounded,
                            label: 'Log Out',
                            onTap: _isProcessing ? null : _confirmLogout,
                          ),
                          SettingsTile(
                            icon: Icons.delete_outline_rounded,
                            label: 'Delete Account',
                            isDestructive: true,
                            onTap: _isProcessing ? null : _confirmDeleteAccount,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet({
    required this.hasExistingPassword,
    required this.onSave,
    required this.onError,
  });

  final bool hasExistingPassword;
  final Future<void> Function(String? currentPassword, String newPassword)
      onSave;
  final ValueChanged<String> onError;

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _hideCurrent = true;
  bool _hideNew = true;
  bool _hideConfirm = true;
  bool _saving = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          16,
          AppSpacing.screenHorizontal,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.hasExistingPassword
                      ? 'Change Password'
                      : 'Set Account Password',
                  style: AppTypography.sectionTitle(),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.hasExistingPassword
                      ? 'Enter your current password and choose a new password.'
                      : 'Add a password to your Rentiq account in addition to OTP sign-in.',
                  style: AppTypography.bodySmall(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                if (widget.hasExistingPassword) ...[
                  CustomTextField(
                    controller: _currentCtrl,
                    hintText: 'Current Password',
                    prefixIcon: Icons.lock_outline_rounded,
                    obscureText: _hideCurrent,
                    suffix: IconButton(
                      onPressed: () =>
                          setState(() => _hideCurrent = !_hideCurrent),
                      icon: Icon(
                        _hideCurrent
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 19,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    validator: (v) => AppValidators.requiredField(
                      v,
                      'Enter current password',
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                CustomTextField(
                  controller: _newCtrl,
                  hintText: 'New Password (min 8 chars)',
                  prefixIcon: Icons.lock_reset_rounded,
                  obscureText: _hideNew,
                  suffix: IconButton(
                    onPressed: () => setState(() => _hideNew = !_hideNew),
                    icon: Icon(
                      _hideNew
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  validator: (v) {
                    final raw = v ?? '';
                    if (raw.length < 8) {
                      return 'Password must be at least 8 characters';
                    }
                    if (!RegExp(r'[A-Za-z]').hasMatch(raw) ||
                        !RegExp(r'\d').hasMatch(raw)) {
                      return 'Include at least 1 letter and 1 number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: _confirmCtrl,
                  hintText: 'Confirm New Password',
                  prefixIcon: Icons.lock_outline_rounded,
                  obscureText: _hideConfirm,
                  suffix: IconButton(
                    onPressed: () =>
                        setState(() => _hideConfirm = !_hideConfirm),
                    icon: Icon(
                      _hideConfirm
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  validator: (v) {
                    if ((v ?? '').isEmpty) {
                      return 'Confirm your new password';
                    }
                    if (v != _newCtrl.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                PrimaryPillButton(
                  label: widget.hasExistingPassword
                      ? 'Update Password'
                      : 'Save Password',
                  isLoading: _saving,
                  onPressed: _saving
                      ? null
                      : () async {
                          if (!(_formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          setState(() => _saving = true);
                          try {
                            await widget.onSave(
                              widget.hasExistingPassword
                                  ? _currentCtrl.text
                                  : null,
                              _newCtrl.text,
                            );
                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                          } catch (e) {
                            if (mounted) {
                              setState(() => _saving = false);
                            }
                            widget.onError(e.toString());
                          }
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteAccountIdentityDialog extends StatefulWidget {
  const _DeleteAccountIdentityDialog({
    required this.email,
    required this.hasPassword,
    required this.onSendOtp,
    required this.onConfirmDelete,
  });

  final String email;
  final bool hasPassword;
  final Future<void> Function() onSendOtp;
  final Future<void> Function({String? currentPassword, String? otpCode})
      onConfirmDelete;

  @override
  State<_DeleteAccountIdentityDialog> createState() =>
      _DeleteAccountIdentityDialogState();
}

class _DeleteAccountIdentityDialogState
    extends State<_DeleteAccountIdentityDialog> {
  final _formKey = GlobalKey<FormState>();
  final _inputCtrl = TextEditingController();
  bool _hidePassword = true;
  bool _otpSent = false;
  bool _sendingOtp = false;
  bool _deleting = false;
  String? _inlineError;

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text('Confirm Identity', style: AppTypography.sectionTitle()),
      content: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.hasPassword
                  ? 'Re-enter your current password to confirm account deletion.'
                  : 'Verify a 5-digit OTP sent to ${widget.email} to confirm deletion.',
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            if (widget.hasPassword)
              CustomTextField(
                controller: _inputCtrl,
                hintText: 'Current Password',
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: _hidePassword,
                suffix: IconButton(
                  onPressed: () =>
                      setState(() => _hidePassword = !_hidePassword),
                  icon: Icon(
                    _hidePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 19,
                    color: AppColors.textSecondary,
                  ),
                ),
                validator: (v) =>
                    AppValidators.requiredField(v, 'Enter current password'),
              )
            else ...[
              if (!_otpSent)
                OutlinedPillButton(
                  label: _sendingOtp ? 'Sending OTP...' : 'Send 5-Digit OTP',
                  height: 44,
                  onPressed: _sendingOtp
                      ? null
                      : () async {
                          setState(() {
                            _sendingOtp = true;
                            _inlineError = null;
                          });
                          try {
                            await widget.onSendOtp();
                            if (mounted) {
                              setState(() {
                                _sendingOtp = false;
                                _otpSent = true;
                              });
                            }
                          } catch (e) {
                            if (mounted) {
                              setState(() {
                                _sendingOtp = false;
                                _inlineError = e.toString();
                              });
                            }
                          }
                        },
                )
              else
                CustomTextField(
                  controller: _inputCtrl,
                  hintText: '5-digit OTP',
                  prefixIcon: Icons.pin_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(AppConstants.otpLength),
                  ],
                  validator: (v) {
                    final raw = (v ?? '').trim();
                    if (raw.length != AppConstants.otpLength) {
                      return 'Enter ${AppConstants.otpLength}-digit OTP';
                    }
                    return null;
                  },
                ),
            ],
            if (_inlineError != null) ...[
              const SizedBox(height: 8),
              Text(
                _inlineError!,
                style: AppTypography.caption(color: AppColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: AppTypography.bodySmall(color: AppColors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _deleting || (!widget.hasPassword && !_otpSent)
              ? null
              : () async {
                  if (!(_formKey.currentState?.validate() ?? false)) return;
                  setState(() {
                    _deleting = true;
                    _inlineError = null;
                  });
                  try {
                    await widget.onConfirmDelete(
                      currentPassword:
                          widget.hasPassword ? _inputCtrl.text : null,
                      otpCode:
                          widget.hasPassword ? null : _inputCtrl.text.trim(),
                    );
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _deleting = false;
                        _inlineError = e.toString();
                      });
                    }
                  }
                },
          child: Text(
            _deleting ? 'Deleting...' : 'Delete Permanently',
            style: AppTypography.bodySmall(color: AppColors.danger)
                .copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
