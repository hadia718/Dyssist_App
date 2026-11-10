import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';

class ChildProfileSetupScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const ChildProfileSetupScreen({super.key, required this.onComplete});

  @override
  State<ChildProfileSetupScreen> createState() =>
      _ChildProfileSetupScreenState();
}

class _ChildProfileSetupScreenState extends State<ChildProfileSetupScreen> {
  final _nameController = TextEditingController();
  String? _selectedAge;
  String? _selectedAvatar;
  bool _isLoading = false;

  // Exact background colors from your Figma design, but using Emojis
  final List<_AvatarItem> _avatars = const [
    _AvatarItem(
        id: 'dino',
        emoji: '🦕',
        name: 'Dino',
        color: Color(0xFFDDF4EB)),
    _AvatarItem(
        id: 'robot',
        emoji: '🤖',
        name: 'Robot',
        color: Color(0xFFDFEDF8)),
    _AvatarItem(
        id: 'kitty',
        emoji: '🐱',
        name: 'Kitty',
        color: Color(0xFFF9EAE1)),
    _AvatarItem(
        id: 'rocket',
        emoji: '🚀',
        name: 'Rocket',
        color: Color(0xFFEBE1F8)),
  ];

  final List<String> _ageOptions = [
    '4', '5', '6', '7', '8', '9', '10', '11', '12', '13', '14', '15'
  ];

  bool get _isValid =>
      _nameController.text.trim().isNotEmpty &&
          _selectedAge != null &&
          _selectedAvatar != null;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_isValid) return;
    setState(() => _isLoading = true);

    try {
      final user = authService.currentUser;
      if (user == null) return;

      await supabase.from('children').insert({
        'parent_id': user.id,
        'name': _nameController.text.trim(),
        'age': int.parse(_selectedAge!),
        'avatar': _selectedAvatar,
      });

      if (mounted) widget.onComplete();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving profile: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB), // Lighter background from Figma
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Area
                    _buildHeader(),
                    const SizedBox(height: 40),

                    // Input Form
                    _buildLabel("Child's First Name"),
                    const SizedBox(height: 12),
                    _buildCustomTextField(),

                    const SizedBox(height: 24),

                    _buildLabel('Age'),
                    const SizedBox(height: 12),
                    _buildCustomDropdown(),

                    const SizedBox(height: 32),

                    // Avatar Selection
                    _buildLabel('Choose an Avatar', center: true),
                    const SizedBox(height: 20),
                    _buildAvatarGrid(),

                    const SizedBox(height: 40),

                    // Save Button
                    _buildSaveButton(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── UI COMPONENTS ────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            color: Color(0xFFDDF4EB),
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Text('👶', style: TextStyle(fontSize: 36)),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          "Let's set up your child's\nprofile!",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: Color(0xFF433E3B),
            height: 1.3,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'This helps us personalize their learning experience',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF7C828D),
          ),
        ),
      ],
    );
  }

  Widget _buildLabel(String text, {bool center = false}) {
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: Color(0xFF433E3B),
      ),
    );
  }

  Widget _buildCustomTextField() {
    return TextField(
      controller: _nameController,
      style: const TextStyle(fontSize: 16),
      decoration: InputDecoration(
        hintText: 'Enter first name',
        hintStyle: const TextStyle(
          color: Color(0xFFA5A9B4),
          fontWeight: FontWeight.w500,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE8ECEF), width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
        ),
      ),
    );
  }

  Widget _buildCustomDropdown() {
    return DropdownButtonFormField<String>(
      value: _selectedAge,
      hint: const Text(
        'Select age',
        style: TextStyle(
          color: Color(0xFFA5A9B4),
          fontWeight: FontWeight.w500,
        ),
      ),
      icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF433E3B)),
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE8ECEF), width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
        ),
      ),
      items: _ageOptions.map((age) {
        return DropdownMenuItem(
          value: age,
          child: Text(
            age,
            style: const TextStyle(fontSize: 16),
          ),
        );
      }).toList(),
      onChanged: (val) => setState(() => _selectedAge = val),
    );
  }

  Widget _buildAvatarGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.95, // slightly taller to fit emoji + label
      ),
      itemCount: _avatars.length,
      itemBuilder: (context, index) {
        final avatar = _avatars[index];
        final isSelected = _selectedAvatar == avatar.id;

        return _AnimatedAvatarCard(
          avatar: avatar,
          isSelected: isSelected,
          onTap: () => setState(() => _selectedAvatar = avatar.id),
        );
      },
    );
  }

  Widget _buildSaveButton() {
    return ElevatedButton(
      onPressed: (_isValid && !_isLoading) ? _handleSave : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF6366F1),
        disabledBackgroundColor: const Color(0xFFD1D5DB),
        minimumSize: const Size(double.infinity, 64),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
      ),
      child: _isLoading
          ? const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
      )
          : const Text(
        'Save Profile',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ─── NEW: ANIMATED AVATAR WIDGET (USING EMOJIS) ───────────────────────────

class _AnimatedAvatarCard extends StatefulWidget {
  final _AvatarItem avatar;
  final bool isSelected;
  final VoidCallback onTap;

  const _AnimatedAvatarCard({
    required this.avatar,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_AnimatedAvatarCard> createState() => _AnimatedAvatarCardState();
}

class _AnimatedAvatarCardState extends State<_AnimatedAvatarCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    // Replicates the "bounce" click effect from your React code
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: widget.avatar.color,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: widget.isSelected ? const Color(0xFF6366F1) : Colors.transparent,
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.isSelected
                    ? const Color(0xFF6366F1).withOpacity(0.35)
                    : Colors.black.withOpacity(0.08),
                blurRadius: widget.isSelected ? 24 : 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        widget.avatar.emoji,
                        style: const TextStyle(fontSize: 42),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.avatar.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF333333),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.isSelected)
                Positioned(
                  top: -8,
                  right: -8,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: Color(0xFF6366F1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check, size: 20, color: Colors.white),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── DATA CLASS ─────────────────────────────────────────────────────────

class _AvatarItem {
  final String id;
  final String emoji;
  final String name;
  final Color color;

  const _AvatarItem({
    required this.id,
    required this.emoji,
    required this.name,
    required this.color,
  });
}