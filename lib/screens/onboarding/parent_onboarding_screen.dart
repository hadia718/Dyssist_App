import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class ParentProfile {
  final String fullName;
  final String email;
  final String password;
  final String diagnosisStatus;
  final List<String> challenges;

  const ParentProfile({
    required this.fullName,
    required this.email,
    required this.password,
    required this.diagnosisStatus,
    required this.challenges,
  });
}

class ParentOnboardingScreen extends StatefulWidget {
  final void Function(ParentProfile profile) onComplete;
  final Map<String, dynamic>? registrationData;

  const ParentOnboardingScreen({
    super.key,
    required this.onComplete,
    this.registrationData,
  });

  @override
  State<ParentOnboardingScreen> createState() => _ParentOnboardingScreenState();
}

class _ParentOnboardingScreenState extends State<ParentOnboardingScreen>
    with SingleTickerProviderStateMixin {

  late int _step;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _passwordCtrl;

  String _diagnosisStatus = '';
  List<String> _challenges = [];

  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  static const _challengeOptions = [
    _Challenge('reading', 'Reading out loud'),
    _Challenge('spelling', 'Spelling'),
    _Challenge('letters', 'Mixing up letters (b/d)'),
    _Challenge('focus', 'Focus'),
  ];

  @override
  void initState() {
    super.initState();
    final reg = widget.registrationData;
    _step = reg != null ? 2 : 1;

    _nameCtrl = TextEditingController(text: reg?['fullName'] ?? '');
    _emailCtrl = TextEditingController(text: reg?['email'] ?? '');
    _passwordCtrl = TextEditingController(text: reg?['password'] ?? '');

    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0.05, 0), end: Offset.zero)
        .animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut));
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _animCtrl.dispose();
    super.dispose();
  }

  bool get _isStep1Valid =>
      _nameCtrl.text.trim().isNotEmpty &&
          _emailCtrl.text.trim().isNotEmpty &&
          _passwordCtrl.text.trim().isNotEmpty;

  bool get _isStep2Valid =>
      _diagnosisStatus.isNotEmpty && _challenges.isNotEmpty;

  void _goToStep(int step) {
    _animCtrl.reset();
    setState(() => _step = step);
    _animCtrl.forward();
  }

  void _handleContinue() {
    if (_step == 1) {
      _goToStep(2);
    } else {
      widget.onComplete(ParentProfile(
        fullName: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text.trim(),
        diagnosisStatus: _diagnosisStatus,
        challenges: _challenges,
      ));
    }
  }

  void _toggleChallenge(String id) {
    setState(() {
      if (_challenges.contains(id)) {
        _challenges = _challenges.where((c) => c != id).toList();
      } else {
        _challenges = [..._challenges, id];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
            child: FadeTransition(
              opacity: _fadeAnim,
              child: SlideTransition(
                position: _slideAnim,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: _step == 1 ? _buildStep1() : _buildStep2(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── STEP 1 — Create Account ──────────────────────────────────────────────

  Widget _buildStep1() {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Welcome, Parent!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "Let's create your account",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 40),

          _buildLabel('Your Full Name'),
          const SizedBox(height: 8),
          _buildTextField(controller: _nameCtrl, hint: 'Enter your full name'),
          const SizedBox(height: 20),

          _buildLabel('Email Address'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _emailCtrl,
            hint: 'your.email@example.com',
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 20),

          _buildLabel('Create Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _passwordCtrl,
            hint: 'Create a secure password',
            obscureText: true,
          ),
          const SizedBox(height: 32),

          _buildContinueButton(
            label: 'Continue',
            enabled: _isStep1Valid,
            onTap: _handleContinue,
          ),
        ],
      ),
    );
  }

  // ─── STEP 2 — About Your Child ────────────────────────────────────────────

  Widget _buildStep2() {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Tell us about your child',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'This helps us personalize their learning',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 40),

          // Diagnosis dropdown
          _buildLabel('Has your child been diagnosed with dyslexia?'),
          const SizedBox(height: 8),
          _buildDropdown(),
          const SizedBox(height: 32),

          // Challenge chips
          _buildLabel('What areas do they find tricky?'),
          const SizedBox(height: 4),
          const Text(
            'Select all that apply',
            style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _challengeOptions.map((opt) {
              final selected = _challenges.contains(opt.id);
              return GestureDetector(
                onTap: () => _toggleChallenge(opt.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFFEEF2FF)
                        : const Color(0xFFF3F4F6),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFF6366F1)
                          : Colors.transparent,
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (selected) ...[
                        Container(
                          width: 20,
                          height: 20,
                          decoration: const BoxDecoration(
                            color: Color(0xFF6366F1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.check,
                              size: 12, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        opt.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? const Color(0xFF6366F1)
                              : const Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 32),

          _buildContinueButton(
            label: 'Next: Create Profile',
            enabled: _isStep2Valid,
            onTap: _handleContinue,
          ),
          const SizedBox(height: 16),

          // Back
          TextButton(
            onPressed: () => _goToStep(1),
            child: const Text(
              '← Back',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Shared helpers ───────────────────────────────────────────────────────

  Widget _buildLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: Color(0xFF333333),
    ),
  );

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    bool obscureText = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide:
          const BorderSide(color: Color(0xFFE5E7EB), width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide:
          const BorderSide(color: Color(0xFF6366F1), width: 2),
        ),
      ),
    );
  }

  Widget _buildDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _diagnosisStatus.isEmpty ? null : _diagnosisStatus,
          hint: const Text(
            'Select an option',
            style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 16),
          ),
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down,
              color: Color(0xFF6B7280)),
          style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
          items: const [
            DropdownMenuItem(value: 'yes', child: Text('Yes')),
            DropdownMenuItem(value: 'no', child: Text('No')),
            DropdownMenuItem(
                value: 'exploring', child: Text('Exploring')),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _diagnosisStatus = val);
          },
        ),
      ),
    );
  }

  Widget _buildContinueButton({
    required String label,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          color: enabled ? const Color(0xFF6366F1) : const Color(0xFFE5E7EB),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: enabled ? Colors.white : const Color(0xFF9CA3AF),
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.arrow_forward,
              color: enabled ? Colors.white : const Color(0xFF9CA3AF),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Challenge data class ─────────────────────────────────────────────────────

class _Challenge {
  final String id;
  final String label;
  const _Challenge(this.id, this.label);
}

// ─── Card wrapper ─────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 24,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}