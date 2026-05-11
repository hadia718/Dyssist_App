import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';

class TeacherProfile {
  final String schoolName;
  final List<String> gradesTaught;
  final String? className; // optional

  const TeacherProfile({
    required this.schoolName,
    required this.gradesTaught,
    this.className,   // optional
  });
}

class TeacherOnboardingScreen extends StatefulWidget {
  final void Function(TeacherProfile profile) onComplete;
  final Map<String, dynamic>? registrationData; // {fullName, email, password, isSSO}

  const TeacherOnboardingScreen({
    super.key,
    required this.onComplete,
    this.registrationData,
  });

  @override
  State<TeacherOnboardingScreen> createState() => _TeacherOnboardingScreenState();
}

class _TeacherOnboardingScreenState extends State<TeacherOnboardingScreen>
    with SingleTickerProviderStateMixin {
  late int _step;
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  String _schoolName = '';
  List<String> _gradesTaught = [];
  String _className = '';

  final List<Map<String, String>> _gradeOptions = const [
    {'id': 'pre-k', 'label': 'Pre-K'},
    {'id': 'k', 'label': 'K'},
    {'id': '1st', 'label': '1st'},
    {'id': '2nd', 'label': '2nd'},
    {'id': '3rd', 'label': '3rd'},
    {'id': '4th', 'label': '4th'},
    {'id': '5th', 'label': '5th+'},
  ];

  @override
  void initState() {
    super.initState();
    _step = widget.registrationData != null ? 2 : 1;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0.08, 0), end: Offset.zero)
        .animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    _animController.reset();
    setState(() => _step = step);
    _animController.forward();
  }

  void _toggleGrade(String gradeId) {
    setState(() {
      if (_gradesTaught.contains(gradeId)) {
        _gradesTaught = _gradesTaught.where((g) => g != gradeId).toList();
      } else {
        _gradesTaught = [..._gradesTaught, gradeId];
      }
    });
  }

  bool get _isStep1Valid => _schoolName.isNotEmpty && _gradesTaught.isNotEmpty;
  bool get _isStep2Valid => true; // class name is optional

  Future<void> _handleNext() async {
    if (_step == 1) {
      _goToStep(2);
    } else {
      // Persist teacher profile to Supabase before navigating away.
      // This sets onboarding_complete = true so re-login skips this screen.
      try {
        await authService.saveTeacherProfile(
          schoolName: _schoolName,
          gradesTaught: _gradesTaught,
          className: _className.isEmpty ? null : _className,
        );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to save profile: $e')),
          );
        }
        return;
      }
      if (mounted) {
        widget.onComplete(TeacherProfile(
          schoolName: _schoolName,
          gradesTaught: _gradesTaught,
          className: _className,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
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

  // ─── STEP 1 ───────────────────────────────────────────────────────────────

  Widget _buildStep1() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Column(
            children: [
              Container(
                width: 80, height: 80,
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF3C7),
                  shape: BoxShape.circle,
                ),
                child: const Center(child: Text('👨‍🏫', style: TextStyle(fontSize: 40))),
              ),
              const SizedBox(height: 16),
              const Text(
                'Tell us about\nyour classroom!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Color(0xFF333333), height: 1.2),
              ),
              const SizedBox(height: 8),
              const Text(
                'This helps us personalize the experience',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
              ),
            ],
          ),

          const SizedBox(height: 32),

          // School Name
          _buildLabel('School Name'),
          const SizedBox(height: 8),
          _buildTextField(
            hint: 'Enter your school name',
            onChanged: (v) => setState(() => _schoolName = v),
          ),

          const SizedBox(height: 28),

          // Grades Taught
          _buildLabel('Grades Taught'),
          const SizedBox(height: 4),
          const Text(
            'Select all that apply',
            style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _gradeOptions.map((grade) => _buildGradeChip(grade)).toList(),
          ),

          const SizedBox(height: 32),

          // Next Button
          _buildPrimaryButton(
            label: 'Next',
            icon: Icons.arrow_forward_rounded,
            enabled: _isStep1Valid,
            onTap: _handleNext,
          ),
        ],
      ),
    );
  }

  // ─── STEP 2 ───────────────────────────────────────────────────────────────

  Widget _buildStep2() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Column(
            children: [
              Container(
                width: 80, height: 80,
                decoration: const BoxDecoration(
                  color: Color(0xFFDBEAFE),
                  shape: BoxShape.circle,
                ),
                child: const Center(child: Text('📝', style: TextStyle(fontSize: 40))),
              ),
              const SizedBox(height: 16),
              const Text(
                "Set up your first class",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Color(0xFF333333), height: 1.2),
              ),
              const SizedBox(height: 8),
              const Text(
                'Optional — you can skip this and do it later.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
              ),
            ],
          ),

          const SizedBox(height: 32),

          // Class Name
          _buildLabel('Class or Group Name (Optional)'),
          const SizedBox(height: 8),
          _buildTextField(
            hint: 'e.g., Morning Reading Group or Grade 3 Homeroom',
            onChanged: (v) => setState(() => _className = v),
          ),

          const SizedBox(height: 24),

          // Examples box
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('💡 Examples:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                SizedBox(height: 8),
                _BulletItem('Grade 3 Homeroom'),
                _BulletItem('Morning Reading Group'),
                _BulletItem('Advanced Readers'),
                _BulletItem('Tuesday Support Class'),
              ],
            ),
          ),

          const SizedBox(height: 32),

          // Go to Dashboard
          _buildPrimaryButton(
            label: _className.isEmpty ? 'Skip for Now' : 'Go to Dashboard',
            icon: _className.isEmpty ? Icons.arrow_forward_rounded : Icons.rocket_launch_rounded,
            enabled: true,
            onTap: _handleNext,
          ),

          const SizedBox(height: 12),

          // Back
          TextButton(
            onPressed: () => _goToStep(1),
            child: const Text(
              '← Back',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)),
            ),
          ),
        ],
      ),
    );
  }

  // ─── SHARED HELPERS ───────────────────────────────────────────────────────

  Widget _buildLabel(String text) => Text(
    text,
    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF333333)),
  );

  Widget _buildTextField({required String hint, required ValueChanged<String> onChanged}) {
    return TextField(
      onChanged: onChanged,
      style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB), width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF6366F1), width: 2),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }

  Widget _buildGradeChip(Map<String, String> grade) {
    final isSelected = _gradesTaught.contains(grade['id']);
    return GestureDetector(
      onTap: () => _toggleGrade(grade['id']!),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFEEF2FF) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(
            color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              Container(
                width: 20, height: 20,
                decoration: const BoxDecoration(color: Color(0xFF6366F1), shape: BoxShape.circle),
                child: const Icon(Icons.check, size: 12, color: Colors.white),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              grade['label']!,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isSelected ? const Color(0xFF6366F1) : const Color(0xFF6B7280),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryButton({
    required String label,
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 56,
        decoration: BoxDecoration(
          color: enabled ? const Color(0xFF6366F1) : const Color(0xFFE5E7EB),
          borderRadius: BorderRadius.circular(16),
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
            Icon(icon, size: 20, color: enabled ? Colors.white : const Color(0xFF9CA3AF)),
          ],
        ),
      ),
    );
  }
}

// ─── Helper Widget ────────────────────────────────────────────────────────────

class _BulletItem extends StatelessWidget {
  final String text;
  const _BulletItem(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)))),
        ],
      ),
    );
  }
}