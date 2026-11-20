import 'package:flutter/material.dart';

import '../../providers/accessibility_provider.dart';
import '../../theme/themed_colors.dart';
class TeacherSettingsScreen extends StatefulWidget {
  const TeacherSettingsScreen({super.key});

  @override
  State<TeacherSettingsScreen> createState() => _TeacherSettingsScreenState();
}

class _TeacherSettingsScreenState extends State<TeacherSettingsScreen> {
  // Appearance
  bool get _isDarkMode =>
      AccessibilityProvider.instance.adultPrefs.theme == AppColorTheme.dark;

  // Notifications
  bool _emailNotifications = true;
  bool _pushNotifications = true;
  bool _assignmentReminders = true;

  // 2FA
  bool _twoFactorEnabled = false;
  bool _showTwoFactorModal = false;
  String _twoFactorStep = 'qr'; // 'qr' | 'verify' | 'success'
  String _verificationCode = '';
  bool _secretKeyCopied = false;
  bool _showDisableConfirm = false;
  bool _showBackupCodes = false;
  bool _backupCodesCopied = false;

  final _secretKey = 'JBSWY3DPEHPK3PXP';
  final _backupCodes = [
    '8HJ9-K2L4-M5N6', 'P7Q8-R9S0-T1U2',
    'V3W4-X5Y6-Z7A8', 'B9C0-D1E2-F3G4',
    'H5I6-J7K8-L9M0', 'N1O2-P3Q4-R5S6',
    'T7U8-V9W0-X1Y2', 'Z3A4-B5C6-D7E8',
  ];

  final _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _handleVerifyCode() {
    if (_verificationCode.length == 6) {
      setState(() => _twoFactorStep = 'success');
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() {
            _twoFactorEnabled = true;
            _showTwoFactorModal = false;
            _twoFactorStep = 'qr';
            _verificationCode = '';
            _codeController.clear();
          });
        }
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid 6-digit code')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF0F4F8)),
      body: Stack(
        children: [
          Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
                  child: Column(
                    children: [
                      _buildAppearanceCard(),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_showTwoFactorModal) _buildTwoFactorModal(),
          if (_showDisableConfirm) _buildDisableConfirmModal(),
          if (_showBackupCodes) _buildBackupCodesModal(),
        ],
      ),
    );
  }

  // ─── Header ───────────────────────────────────────────────
  Widget _buildHeader(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6)), ThemedColors.bg(const Color(0xFFEC4899))],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 52, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white).withOpacity(0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_back, color: ThemedColors.fg(Colors.white), size: 18),
                  const SizedBox(width: 6),
                  Text('Back', style: TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 14)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Settings',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
          const SizedBox(height: 6),
          Text('Customize your experience and manage your preferences',
              style: TextStyle(fontSize: 13, color: ThemedColors.fg(Colors.white70))),
        ],
      ),
    );
  }

  // ─── Appearance ───────────────────────────────────────────
  Widget _buildAppearanceCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(_isDarkMode ? Icons.dark_mode : Icons.light_mode,
                color: ThemedColors.fg(const Color(0xFF6366F1)), size: 22),
            const SizedBox(width: 10),
            Text('Appearance',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
          ]),
          const SizedBox(height: 20),
          _settingRow(
            title: 'Dark Mode',
            subtitle: 'Switch between light and dark themes',
            value: _isDarkMode,
            onChanged: (v) async {
              final a11y = AccessibilityProvider.instance;
              await a11y.saveAdultDisplay(a11y.adultPrefs.copyWith(
                  theme: v ? AppColorTheme.dark : AppColorTheme.light));
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }

  // ─── Notifications ────────────────────────────────────────
  Widget _buildNotificationsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.notifications_outlined, color: ThemedColors.fg(const Color(0xFF6366F1)), size: 22),
            const SizedBox(width: 10),
            Text('Notifications',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
          ]),
          const SizedBox(height: 20),
          _settingRow(
            title: 'Email Notifications',
            subtitle: 'Receive updates via email',
            value: _emailNotifications,
            onChanged: (v) => setState(() => _emailNotifications = v),
          ),
          const Divider(height: 24),
          _settingRow(
            title: 'Push Notifications',
            subtitle: 'Get instant notifications on your device',
            value: _pushNotifications,
            onChanged: (v) => setState(() => _pushNotifications = v),
          ),
          const Divider(height: 24),
          _settingRow(
            title: 'Assignment Reminders',
            subtitle: 'Remind about upcoming deadlines',
            value: _assignmentReminders,
            onChanged: (v) => setState(() => _assignmentReminders = v),
          ),
        ],
      ),
    );
  }

  // ─── Security ─────────────────────────────────────────────
  Widget _buildSecurityCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.shield_outlined, color: ThemedColors.fg(const Color(0xFF6366F1)), size: 22),
            const SizedBox(width: 10),
            Text('Security',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
          ]),
          const SizedBox(height: 20),
          // Change Password
          GestureDetector(
            onTap: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Change password functionality')),
            ),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
              ),
              child: Text('Change Password',
                  style: TextStyle(fontSize: 16, color: ThemedColors.fg(const Color(0xFF333333)))),
            ),
          ),
          const SizedBox(height: 16),
          // 2FA Section
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFF9FAFB)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text('Two-Factor Authentication',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                  ),
                  if (_twoFactorEnabled) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: ThemedColors.bg(const Color(0xFF10B981)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text('Enabled',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
                    ),
                  ],
                ]),
                const SizedBox(height: 4),
                Text('Add an extra layer of security to your account',
                    style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                const SizedBox(height: 12),
                if (_twoFactorEnabled) ...[
                  _outlineBtn('Disable Two-Factor Authentication',
                      color: ThemedColors.bg(const Color(0xFFEF4444)),
                      onTap: () => setState(() => _showDisableConfirm = true)),
                  const SizedBox(height: 8),
                  _outlineBtn('View Backup Codes',
                      color: ThemedColors.bg(const Color(0xFF6366F1)),
                      onTap: () => setState(() => _showBackupCodes = true)),
                ] else
                  _gradientBtn('Enable Two-Factor Authentication',
                      onTap: () => setState(() {
                        _showTwoFactorModal = true;
                        _twoFactorStep = 'qr';
                        _verificationCode = '';
                        _codeController.clear();
                      })),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Save button ──────────────────────────────────────────
  Widget _buildSaveButton(BuildContext context) {
    return GestureDetector(
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Settings saved successfully!')),
        );
        Navigator.pop(context);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: Text('Save Settings',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white))),
        ),
      ),
    );
  }

  // ─── 2FA Modal ────────────────────────────────────────────
  Widget _buildTwoFactorModal() {
    return _modalScaffold(
      onDismiss: () => setState(() => _showTwoFactorModal = false),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Expanded(
              child: Text(
                _twoFactorStep == 'qr' ? 'Set Up Two-Factor Authentication'
                    : _twoFactorStep == 'verify' ? 'Verify Your Code'
                    : 'Success!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333))),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => _showTwoFactorModal = false),
              child: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF6B7280))),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            _twoFactorStep == 'qr' ? 'Scan the QR code with your authenticator app'
                : _twoFactorStep == 'verify' ? 'Enter the 6-digit code from your authenticator app'
                : 'Two-Factor Authentication has been enabled',
            style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
          ),
          const SizedBox(height: 20),
          if (_twoFactorStep == 'qr') _buildQRStep(),
          if (_twoFactorStep == 'verify') _buildVerifyStep(),
          if (_twoFactorStep == 'success') _buildSuccessStep(),
        ],
      ),
    );
  }

  Widget _buildQRStep() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          height: 200,
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFF9FAFB)),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code, size: 64, color: ThemedColors.fg(const Color(0xFF6B7280))),
              const SizedBox(height: 8),
              Text('QR Code', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              Text('Scan with your authenticator app',
                  style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFEFF6FF)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ThemedColors.line(const Color(0xFFDBEAFE))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('How to set up:', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF1E40AF)))),
              const SizedBox(height: 6),
              Text('1. Download Google Authenticator or Authy\n2. Scan the QR code above\n3. Enter the 6-digit code to verify',
                  style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF1E40AF)), height: 1.6)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Or enter this key manually:',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
              ),
              child: Text(_secretKey,
                  style: TextStyle(fontSize: 14, fontFamily: 'monospace', color: ThemedColors.fg(const Color(0xFF333333)))),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              setState(() => _secretKeyCopied = true);
              Future.delayed(const Duration(seconds: 2), () {
                if (mounted) setState(() => _secretKeyCopied = false);
              });
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _secretKeyCopied ? ThemedColors.bg(const Color(0xFF10B981)) : ThemedColors.bg(const Color(0xFF6366F1)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(_secretKeyCopied ? Icons.check : Icons.copy,
                  color: ThemedColors.fg(Colors.white), size: 20),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        _gradientBtn('Next: Verify Code',
            onTap: () => setState(() => _twoFactorStep = 'verify')),
      ],
    );
  }

  Widget _buildVerifyStep() {
    return Column(
      children: [
        Container(
          width: 64, height: 64,
          decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEFF6FF)), shape: BoxShape.circle),
          child: Icon(Icons.key, color: ThemedColors.fg(const Color(0xFF6366F1)), size: 32),
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: Text('Enter 6-digit code:',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333)))),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _codeController,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, letterSpacing: 8, fontFamily: 'monospace'),
          decoration: InputDecoration(
            counterText: '',
            hintText: '000000',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
          ),
          onChanged: (v) => setState(() => _verificationCode = v.replaceAll(RegExp(r'\D'), '')),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _outlineBtn('Back', onTap: () => setState(() => _twoFactorStep = 'qr'))),
          const SizedBox(width: 8),
          Expanded(child: _gradientBtn('Verify & Enable',
              onTap: _verificationCode.length == 6 ? _handleVerifyCode : null)),
        ]),
      ],
    );
  }

  Widget _buildSuccessStep() {
    return Column(
      children: [
        Container(
          width: 80, height: 80,
          decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFD1FAE5)), shape: BoxShape.circle),
          child: Icon(Icons.check, color: ThemedColors.fg(const Color(0xFF10B981)), size: 40),
        ),
        const SizedBox(height: 16),
        Text('All Set!',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 8),
        Text('Your account is now protected with Two-Factor Authentication',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
      ],
    );
  }

  // ─── Disable confirm modal ────────────────────────────────
  Widget _buildDisableConfirmModal() {
    return _modalScaffold(
      onDismiss: () => setState(() => _showDisableConfirm = false),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Disable Two-Factor Authentication?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 8),
          Text('Are you sure? Your account will be less secure.',
              style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: _outlineBtn('Cancel',
                onTap: () => setState(() => _showDisableConfirm = false))),
            const SizedBox(width: 12),
            Expanded(child: GestureDetector(
              onTap: () => setState(() {
                _twoFactorEnabled = false;
                _showDisableConfirm = false;
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFEF4444)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(child: Text('Disable',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white)))),
              ),
            )),
          ]),
        ],
      ),
    );
  }

  // ─── Backup codes modal ───────────────────────────────────
  Widget _buildBackupCodesModal() {
    return _modalScaffold(
      onDismiss: () => setState(() => _showBackupCodes = false),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Backup Codes',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 8),
          Text('Save these codes in a secure location. Each code can only be used once.',
              style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFF9FAFB)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 3,
              children: _backupCodes.map((code) => Container(
                decoration: BoxDecoration(
                  color: ThemedColors.bg(Colors.white),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0))),
                ),
                child: Center(
                  child: Text(code,
                      style: TextStyle(fontSize: 13, fontFamily: 'monospace',
                          fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                ),
              )).toList(),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: GestureDetector(
              onTap: () {
                setState(() => _backupCodesCopied = true);
                Future.delayed(const Duration(seconds: 2), () {
                  if (mounted) setState(() => _backupCodesCopied = false);
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _backupCodesCopied
                        ? [ThemedColors.bg(const Color(0xFF10B981)), ThemedColors.bg(const Color(0xFF10B981))]
                        : [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_backupCodesCopied ? Icons.check : Icons.copy,
                        color: ThemedColors.fg(Colors.white), size: 18),
                    const SizedBox(width: 8),
                    Text(_backupCodesCopied ? 'Copied!' : 'Copy All',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white))),
                  ],
                )),
              ),
            )),
            const SizedBox(width: 8),
            Expanded(child: _outlineBtn('Close', onTap: () => setState(() => _showBackupCodes = false))),
          ]),
        ],
      ),
    );
  }

  // ─── Helpers ──────────────────────────────────────────────
  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: child,
    );
  }

  Widget _settingRow({required String title, required String subtitle, required bool value, required ValueChanged<bool> onChanged}) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged, activeColor: ThemedColors.bg(const Color(0xFF6366F1))),
      ],
    );
  }

  Widget _gradientBtn(String label, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: onTap != null
                ? [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))]
                : [ThemedColors.bg(const Color(0xFFE2E8F0)), ThemedColors.bg(const Color(0xFFE2E8F0))],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(child: Text(label,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                color: onTap != null ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF9CA3AF))))),
      ),
    );
  }

  Widget _outlineBtn(String label, {required VoidCallback? onTap, Color color = const Color(0xFF6B7280)}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color == ThemedColors.line(const Color(0xFF6B7280)) ? ThemedColors.line(const Color(0xFFE2E8F0)) : color, width: 2),
        ),
        child: Center(child: Text(label,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color))),
      ),
    );
  }

  Widget _modalScaffold({required Widget child, required VoidCallback onDismiss}) {
    return GestureDetector(
      onTap: onDismiss,
      child: Container(
        color: ThemedColors.bg(Colors.black).withOpacity(0.5),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(20)),
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );
  }
}