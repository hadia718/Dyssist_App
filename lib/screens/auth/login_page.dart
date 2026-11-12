import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class LoginPage extends StatefulWidget {
  final void Function(String role) onRoleSelect;

  const LoginPage({super.key, required this.onRoleSelect});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<double> _scaleAnim;

  final List<_RoleItem> _roles = const [
    _RoleItem(
      id: 'child',
      title: 'Child',
      description: 'Start learning and playing!',
      icon: Icons.person_outline,
      color: Color(0xFF3B82F6), // blue-500
    ),
    _RoleItem(
      id: 'parent',
      title: 'Parent',
      description: "Monitor your child's progress.",
      icon: Icons.people_outline,
      color: Color(0xFF10B981), // green-500
    ),
    _RoleItem(
      id: 'teacher',
      title: 'Teacher',
      description: 'Track student performance.',
      icon: Icons.school_outlined,
      color: Color(0xFF8B5CF6), // purple-500
    ),
    _RoleItem(
      id: 'admin',
      title: 'Admin',
      description: 'Manage the platform.',
      icon: Icons.shield_outlined,
      color: Color(0xFFF97316), // orange-500
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _scaleAnim = Tween<double>(begin: 0.9, end: 1.0)
        .animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background image
          Image.asset(
            'assets/images/background.png',
            fit: BoxFit.cover,
          ),
          // Content
          SafeArea(
            child: FadeTransition(
              opacity: _fadeAnim,
              child: ScaleTransition(
                scale: _scaleAnim,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isDesktop = constraints.maxWidth >= 768;
                    return isDesktop ? _buildDesktop() : _buildMobile();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── HEADER ───────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/logo.png',
              width: 56,
              height: 56,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 4),
            const Text(
              'Dyssist',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Your Learning Partner',
          style: TextStyle(
            fontSize: 18,
            color: Color(0xE6FFFFFF), // white/90
          ),
        ),
      ],
    );
  }

  // ─── MOBILE ───────────────────────────────────────────────────────────────

  Widget _buildMobile() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: Column(
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          ...List.generate(_roles.length, (i) {
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 300 + i * 80),
              curve: Curves.easeOut,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(-20 * (1 - value), 0),
                  child: child,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _MobileRoleCard(
                  role: _roles[i],
                  onTap: () => widget.onRoleSelect(_roles[i].id),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          const Text(
            'New here? Click on any role to get started!',
            style: TextStyle(color: Color(0xCCFFFFFF)),
          ),
        ],
      ),
    );
  }

  // ─── DESKTOP ──────────────────────────────────────────────────────────────

  Widget _buildDesktop() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                _buildHeader(),
                const SizedBox(height: 48),
                Wrap(
                  alignment: WrapAlignment.center,
                  runSpacing: 24,
                  children: List.generate(_roles.length, (i) {
                    return TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: Duration(milliseconds: 400 + i * 100),
                      curve: Curves.easeOut,
                      builder: (context, value, child) => Opacity(
                        opacity: value,
                        child: Transform.translate(
                          offset: Offset(0, 20 * (1 - value)),
                          child: child,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: SizedBox(
                          width: 200,
                          child: _DesktopRoleCard(
                            role: _roles[i],
                            onTap: () => widget.onRoleSelect(_roles[i].id),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 32),
                const Text(
                  'New here? Click on any role to get started!',
                  style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Role Data ────────────────────────────────────────────────────────────────

class _RoleItem {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  const _RoleItem({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
  });
}

// ─── Mobile Role Card ─────────────────────────────────────────────────────────

class _MobileRoleCard extends StatelessWidget {
  final _RoleItem role;
  final VoidCallback onTap;

  const _MobileRoleCard({required this.role, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: role.color,
                shape: BoxShape.circle,
              ),
              child: Icon(role.icon, color: Colors.white, size: 32),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    role.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    role.description,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF6B7280),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF9CA3AF), size: 24),
          ],
        ),
      ),
    );
  }
}

// ─── Desktop Role Card ────────────────────────────────────────────────────────

class _DesktopRoleCard extends StatefulWidget {
  final _RoleItem role;
  final VoidCallback onTap;

  const _DesktopRoleCard({required this.role, required this.onTap});

  @override
  State<_DesktopRoleCard> createState() => _DesktopRoleCardState();
}

class _DesktopRoleCardState extends State<_DesktopRoleCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          transform: Matrix4.identity()..scale(_hovered ? 1.05 : 1.0),
          transformAlignment: Alignment.center,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: const Color(0xFFE5E7EB), width: 4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(_hovered ? 0.15 : 0.06),
                blurRadius: _hovered ? 24 : 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: widget.role.color,
                  shape: BoxShape.circle,
                ),
                child: Icon(widget.role.icon, color: Colors.white, size: 48),
              ),
              const SizedBox(height: 16),
              Text(
                widget.role.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.role.description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF6B7280),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.onTap,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
                  child: const Text(
                    'Select',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}