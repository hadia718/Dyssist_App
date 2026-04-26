import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
class ChildProfile {
  final String firstName;
  final String age;
  final String avatar;

  const ChildProfile({
    required this.firstName,
    required this.age,
    required this.avatar,
  });
}

class ChildProfileSetupScreen extends StatefulWidget {
  final void Function(ChildProfile profile) onComplete;

  const ChildProfileSetupScreen({super.key, required this.onComplete});

  @override
  State<ChildProfileSetupScreen> createState() => _ChildProfileSetupScreenState();
}

class _ChildProfileSetupScreenState extends State<ChildProfileSetupScreen>
    with SingleTickerProviderStateMixin {
  String _firstName = '';
  String _age = '';
  String _selectedAvatar = '';

  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  static const List<Map<String, dynamic>> _avatars = [
    {'id': 'dino',   'emoji': '🦕', 'name': 'Dino',   'color': Color(0xFFD6F8E8)},
    {'id': 'robot',  'emoji': '🤖', 'name': 'Robot',  'color': Color(0xFFD6E9F8)},
    {'id': 'cat',    'emoji': '🐱', 'name': 'Kitty',  'color': Color(0xFFF8E6D6)},
    {'id': 'rocket', 'emoji': '🚀', 'name': 'Rocket', 'color': Color(0xFFE8D6F8)},
  ];

  static const List<int> _ageOptions = [4,5,6,7,8,9,10,11,12,13,14,15];

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  bool get _isValid => _firstName.isNotEmpty && _age.isNotEmpty && _selectedAvatar.isNotEmpty;

  void _handleSave() {
    if (_isValid) {
      widget.onComplete(ChildProfile(firstName: _firstName, age: _age, avatar: _selectedAvatar));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Stack(
          children: [
            // ── Scrollable content
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 120),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: const [
                          BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, 4)),
                        ],
                      ),
                      padding: const EdgeInsets.all(40),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildHeader(),
                          const SizedBox(height: 36),
                          _buildFirstNameField(),
                          const SizedBox(height: 28),
                          _buildAgeDropdown(),
                          const SizedBox(height: 36),
                          _buildAvatarGrid(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ── Fixed bottom button
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xFFF8F9FC), Color(0xFFF8F9FC), Colors.transparent],
                    stops: [0.0, 0.85, 1.0],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: _buildSaveButton(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── HEADER ───────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 80, height: 80,
          decoration: const BoxDecoration(color: Color(0xFFD6F8E8), shape: BoxShape.circle),
          child: const Center(child: Text('👶', style: TextStyle(fontSize: 40))),
        ),
        const SizedBox(height: 16),
        const Text(
          "Let's set up your\nchild's profile!",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 28, fontWeight: FontWeight.w800,
            color: Color(0xFF333333), height: 1.25,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'This helps us personalize their learning experience',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
        ),
      ],
    );
  }

  // ─── FIRST NAME ───────────────────────────────────────────────────────────

  Widget _buildFirstNameField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label("Child's First Name"),
        const SizedBox(height: 10),
        TextField(
          onChanged: (v) => setState(() => _firstName = v),
          style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
          decoration: InputDecoration(
            hintText: 'Enter first name',
            hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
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
        ),
      ],
    );
  }

  // ─── AGE DROPDOWN ─────────────────────────────────────────────────────────

  Widget _buildAgeDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Age'),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _age.isEmpty ? null : _age,
          hint: const Text('Select age', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 16)),
          onChanged: (v) => setState(() => _age = v ?? ''),
          style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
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
          borderRadius: BorderRadius.circular(16),
          items: _ageOptions.map((age) => DropdownMenuItem(
            value: age.toString(),
            child: Text('$age years old'),
          )).toList(),
        ),
      ],
    );
  }

  // ─── AVATAR GRID ──────────────────────────────────────────────────────────

  Widget _buildAvatarGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _label('Choose an Avatar', centered: true),
        const SizedBox(height: 20),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: _avatars.map((av) => _buildAvatarCard(av)).toList(),
        ),
      ],
    );
  }

  Widget _buildAvatarCard(Map<String, dynamic> av) {
    final isSelected = _selectedAvatar == av['id'];
    return GestureDetector(
      onTap: () => setState(() => _selectedAvatar = av['id'] as String),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: av['color'] as Color,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
                width: 3,
              ),
              boxShadow: [
                BoxShadow(
                  color: isSelected
                      ? const Color(0xFF6366F1).withOpacity(0.35)
                      : Colors.black.withOpacity(0.08),
                  blurRadius: isSelected ? 16 : 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(av['emoji'] as String, style: const TextStyle(fontSize: 36)),
                const SizedBox(height: 6),
                Text(
                  av['name'] as String,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF333333),
                  ),
                ),
              ],
            ),
          ),
          if (isSelected)
            Positioned(
              top: -8, right: -8,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 200),
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  width: 28, height: 28,
                  decoration: const BoxDecoration(
                    color: Color(0xFF6366F1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, size: 16, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─── SAVE BUTTON ──────────────────────────────────────────────────────────

  Widget _buildSaveButton() {
    return GestureDetector(
      onTap: _isValid ? _handleSave : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 60,
        decoration: BoxDecoration(
          gradient: _isValid
              ? const LinearGradient(
            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          )
              : null,
          color: _isValid ? null : const Color(0xFFD1D5DB),
          borderRadius: BorderRadius.circular(16),
          boxShadow: _isValid
              ? [const BoxShadow(color: Color(0x666366F1), blurRadius: 24, offset: Offset(0, 6))]
              : null,
        ),
        child: const Center(
          child: Text(
            'Save Profile',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ),
      ),
    );
  }

  // ─── UTIL ─────────────────────────────────────────────────────────────────

  Widget _label(String text, {bool centered = false}) => Text(
    text,
    textAlign: centered ? TextAlign.center : TextAlign.start,
    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF333333)),
  );
}