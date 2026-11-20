// lib/screens/shared/settings_screen.dart

import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../services/parent_profile_service.dart';
import '../../providers/accessibility_provider.dart';

import '../../theme/themed_colors.dart';
class SettingsScreen extends StatefulWidget {
  final VoidCallback onBack;
  final String role;

  const SettingsScreen({super.key, required this.onBack, this.role = 'parent'});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool get _isDarkMode =>
      AccessibilityProvider.instance.adultPrefs.theme == AppColorTheme.dark;
  bool _showAddAccountModal = false;
  bool _showPassword = false;
  String _accountName = 'Parent';
  String _accountEmail = '';
  bool _loading = true;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();


  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      if (widget.role == 'parent') {
        final data = await ParentProfileService.load();
        if (data != null && mounted) {
          _accountName = data.name.isEmpty ? 'Parent' : data.name;
          _accountEmail = data.email;
        }
      } else {
        _accountName = widget.role == 'teacher' ? 'Teacher' : 'System Admin';
        _accountEmail = authService.currentUser?.email ?? '';
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleAddAccount() {
    if (_emailController.text.isNotEmpty &&
        _passwordController.text.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
            Text('Adding account for: ${_emailController.text}')),
      );
      setState(() {
        _showAddAccountModal = false;
        _emailController.clear();
        _passwordController.clear();
        _showPassword = false;
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
    }
  }

  void _showAddAccount() {
    showDialog(
      context: context,
      builder: (_) => _buildAddAccountDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F3F0)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _buildAppearanceCard(),
                  if (widget.role != 'parent') ...[
                    const SizedBox(height: 16),
                    _buildAccountCard(),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ThemedColors.bg(const Color(0xFF667eea)),
            ThemedColors.bg(const Color(0xFF764ba2)),
            ThemedColors.bg(const Color(0xFFf093fb)),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: widget.onBack,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(Colors.white).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.arrow_back,
                          color: ThemedColors.fg(Colors.white), size: 16),
                      const SizedBox(width: 6),
                      Text('Back',
                          style: TextStyle(
                              color: ThemedColors.fg(Colors.white), fontSize: 13)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Settings',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(Colors.white),
                  shadows: [
                    Shadow(
                        color: ThemedColors.bg(Colors.black26),
                        offset: const Offset(0, 2),
                        blurRadius: 4)
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Customize your experience and manage your account',
                style: TextStyle(
                    fontSize: 13,
                    color: ThemedColors.fg(Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Appearance Card ───────────────────────────────────────────────────────

  Widget _buildAppearanceCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFEFF6FF)), shape: BoxShape.circle),
                child: Icon(
                  _isDarkMode ? Icons.dark_mode : Icons.light_mode,
                  color: _isDarkMode
                      ? ThemedColors.fg(const Color(0xFF4A90E2))
                      : ThemedColors.fg(const Color(0xFFF59E0B)),
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Appearance Settings',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF333333)))),
                    const SizedBox(height: 2),
                    Text(
                        'Customize the visual appearance of your dashboard',
                        style: TextStyle(
                            fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Dark mode toggle row
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFF9FAFB)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Dark Mode',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      const SizedBox(height: 4),
                      Text(
                          'Switch between light and dark themes for better comfort',
                          style: TextStyle(
                              fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                ),
                Switch(
                  value: _isDarkMode,
                  onChanged: (v) async {
                    final a11y = AccessibilityProvider.instance;
                    await a11y.saveAdultDisplay(a11y.adultPrefs.copyWith(
                        theme: v ? AppColorTheme.dark : AppColorTheme.light));
                    if (mounted) setState(() {});
                  },
                  activeColor: ThemedColors.bg(const Color(0xFF667eea)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Account Card ──────────────────────────────────────────────────────────

  Widget _buildAccountCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFF3E8FF)), shape: BoxShape.circle),
                child: Icon(Icons.group,
                    color: ThemedColors.fg(const Color(0xFF8B5CF6)), size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Account Management',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF333333)))),
                    const SizedBox(height: 2),
                    Text(
                        'Manage multiple accounts and switch between them',
                        style: TextStyle(
                            fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Current account tile
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFF9FAFB)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFF667eea)), shape: BoxShape.circle),
                  child: Center(
                    child: Text((_accountName.trim().isEmpty ? 'P' : _accountName.trim().split(RegExp(r'\s+')).take(2).map((e) => e[0]).join().toUpperCase()),
                        style: TextStyle(
                            color: ThemedColors.fg(Colors.white),
                            fontWeight: FontWeight.w600,
                            fontSize: 14)),
                  ),
                ),
                const SizedBox(width: 12),
                 Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_accountName,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      Text(_accountEmail,
                          style: TextStyle(
                              fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFF10B981)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('Active',
                      style: TextStyle(
                          color: ThemedColors.fg(Colors.white),
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Add account button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _showAddAccount,
              icon: const Icon(Icons.group_add, size: 20),
              label: const Text('Add Another Account'),
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemedColors.bg(const Color(0xFF667eea)),
                foregroundColor: ThemedColors.fg(Colors.white),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                textStyle: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Add Account Dialog ────────────────────────────────────────────────────

  Widget _buildAddAccountDialog() {
    return StatefulBuilder(
      builder: (context, setDialogState) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add Account',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 6),
              Text(
                  'Sign in to add another account to your dashboard',
                  style: TextStyle(
                      fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              const SizedBox(height: 24),
              // Email field
              Text('Email or Phone Number',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 8),
              TextField(
                controller: _emailController,
                style: const TextStyle(fontSize: 15),
                decoration: _inputDecoration('Enter email or phone'),
              ),
              const SizedBox(height: 16),
              // Password field
              Text('Password',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 8),
              TextField(
                controller: _passwordController,
                obscureText: !_showPassword,
                style: const TextStyle(fontSize: 15),
                decoration: _inputDecoration('Enter password').copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: ThemedColors.fg(const Color(0xFF6B7280)),
                    ),
                    onPressed: () => setDialogState(
                            () => _showPassword = !_showPassword),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Buttons
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _handleAddAccount();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ThemedColors.bg(const Color(0xFF10B981)),
                        foregroundColor: ThemedColors.fg(Colors.white),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        padding:
                        const EdgeInsets.symmetric(vertical: 13),
                        textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600),
                      ),
                      child: const Text('Login'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        _emailController.clear();
                        _passwordController.clear();
                        setState(() => _showPassword = false);
                        Navigator.pop(context);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ThemedColors.fg(const Color(0xFF6B7280)),
                        side: BorderSide(
                            color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        padding:
                        const EdgeInsets.symmetric(vertical: 13),
                        textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle:
      TextStyle(color: ThemedColors.fg(const Color(0xFFB0B0B0)), fontSize: 14),
      contentPadding:
      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide:
        BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide:
        BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide:
        BorderSide(color: ThemedColors.line(const Color(0xFF667eea)), width: 2),
      ),
      filled: true,
      fillColor: ThemedColors.bg(Colors.white),
    );
  }
}