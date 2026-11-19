import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import '../../services/auth_service.dart';


class AuthScreen extends StatefulWidget {
  final String? role;       // null when opened from login flow (role resolved from DB)
  final bool initialSignUp; // true when coming from role selection
  final void Function(bool isSignUp, Map<String, dynamic>? registrationData) onAuthenticate;

  const AuthScreen({
    super.key,
    this.role,
    this.initialSignUp = false,
    required this.onAuthenticate,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}


class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late bool _isSignUp;
  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _isLoading = false;
  String? _errorMessage;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _isSignUp = widget.initialSignUp;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnim =
        CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _slideAnim =
        Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(
            CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String get _roleLabel {
    switch (widget.role) {
      case 'parent':
        return 'Parent';
      case 'teacher':
        return 'Teacher';
      case 'admin':
        return 'School Admin';
      default:
        return widget.role ?? '';
    }
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w\-.+]+@([\w-]+\.)+[\w-]{2,}$').hasMatch(email);
  }

  // ── Auth logic ─────────────────────────────────────────────────


  Future<void> _handleSubmit() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {

      if (_isSignUp) {
        // Validation
        if (_nameController.text.trim().isEmpty ||
            _emailController.text.trim().isEmpty ||
            _passwordController.text.trim().isEmpty ||
            _confirmPasswordController.text.trim().isEmpty) {
          setState(() => _errorMessage = 'Please fill in all fields.');
          return;
        }
        if (!_isValidEmail(_emailController.text.trim())) {
          setState(() => _errorMessage = 'Please enter a valid email address.');
          return;
        }
        if (_passwordController.text.trim().length < 6) {
          setState(() => _errorMessage = 'Password must be at least 6 characters.');
          return;
        }
        if (_passwordController.text.trim() !=
            _confirmPasswordController.text.trim()) {
          setState(() => _errorMessage = 'Passwords do not match.');
          return;
        }

        final response = await authService.signUpWithEmail(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
          fullName: _nameController.text.trim(),
          role: widget.role ?? 'parent',
        );

        // Supabase hides duplicate emails: it returns a fake user with an
        // empty identities list and sends no email. Detect it and tell the user.
        if (response.user != null &&
            (response.user!.identities?.isEmpty ?? false)) {
          if (mounted) {
            setState(() => _errorMessage =
            'This email is already registered. Please log in instead.');
          }
          return;
        }

        if (response.user != null && mounted) {
          // Navigate to email verification screen
          Navigator.pushNamed(
            context,
            AppRoutes.emailVerification,
            arguments: {
              'email': _emailController.text.trim(),
              'role': widget.role,
              'password': _passwordController.text.trim(),
            },
          );
        }
      } else {
        // Login validation
        if (_emailController.text.trim().isEmpty ||
            _passwordController.text.trim().isEmpty) {
          setState(() => _errorMessage = 'Please fill in all fields.');
          return;
        }
        if (!_isValidEmail(_emailController.text.trim())) {
          setState(() => _errorMessage = 'Please enter a valid email address.');
          return;
        }

        final email = _emailController.text.trim();
        final password = _passwordController.text.trim();

        // Normal Supabase login (admins use a real account with role 'admin').
        await authService.signInWithEmail(
          email: email,
          password: password,
        );

        if (mounted) {
          // Check if email is verified
          if (!authService.isEmailVerified) {
            Navigator.pushNamed(
              context,
              AppRoutes.emailVerification,
              arguments: {
                'email': email,
                'role': widget.role,
              },
            );
            return;
          }

          final profile = await authService.getProfile();
          final role = profile?['role'] as String? ?? widget.role ?? 'parent';
          await _navigateAfterLogin(role);
        }
      }
    } on AuthException catch (e) {
      setState(() => _errorMessage = e.message);
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleLogin() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await authService.signInWithGoogle();
      if (response == null) return; // user cancelled

      if (mounted) {
        final isComplete = await authService.isProfileComplete();
        if (!mounted) return;
        if (!isComplete) {
          // New Google user — collect name
          Navigator.pushNamed(
            context,
            AppRoutes.ssoNameCollection,
            arguments: {
              'role': widget.role,
              'onComplete': (String name) async {
                await authService.updateProfile(
                  fullName: name,
                  role: widget.role ?? 'parent',
                );
                if (mounted) _navigateAfterLogin(widget.role ?? 'parent');
              },
            },
          );
        } else {
          final profile = await authService.getProfile();
          final role = profile?['role'] as String? ?? widget.role ?? 'parent';
          _navigateAfterLogin(role);
        }
      }
    } on AuthException catch (e) {
      setState(() => _errorMessage = e.message);
    } catch (e) {
      debugPrint('Google Sign-In Error: $e');
      setState(() => _errorMessage = 'Google sign in failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _navigateAfterLogin(String role) async {
    switch (role) {
      case 'child':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.childDashboard, (r) => false);
        break;
      case 'parent':
      // Check if child profile already exists
        final hasChild = await authService.hasChildProfile();
        if (mounted) {
          if (hasChild) {
            Navigator.pushNamedAndRemoveUntil(
                context, AppRoutes.returningUser, (r) => false);
          } else {
            Navigator.pushNamedAndRemoveUntil(
                context, AppRoutes.childProfileSetup, (r) => false);
          }
        }
        break;
      case 'teacher':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.teacherDashboard, (r) => false);
        break;
      case 'admin':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.adminDashboard, (r) => false);
        break;
      default:
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.returningUser, (r) => false);
    }
  }

  // ── Build ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 768;
          return isDesktop ? _buildDesktop() : _buildMobile();
        },
      ),
    );
  }

  Widget _buildMobile() {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildBackButton(),
                const SizedBox(height: 16),
                _buildLogo(size: 64),
                const SizedBox(height: 24),
                _buildHeader(titleSize: 28, subtitleSize: 15),
                const SizedBox(height: 24),
                _buildSSOButtons(),
                const SizedBox(height: 24),
                _buildDivider(),
                const SizedBox(height: 24),
                _buildForm(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktop() {
    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFEEF2FF),
                  Color(0xFFE0E7FF),
                  Color(0xFFFCE7F3)
                ],
              ),
            ),
            child: Center(
              child: FadeTransition(
                opacity: _fadeAnim,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('📚', style: TextStyle(fontSize: 80)),
                    SizedBox(height: 32),
                    Text('Empower Learning',
                        style: TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF333333))),
                    SizedBox(height: 16),
                    SizedBox(
                      width: 400,
                      child: Text(
                        'Supporting children with dyslexia through personalized, AI-powered learning experiences',
                        textAlign: TextAlign.center,
                        style:
                        TextStyle(fontSize: 18, color: Color(0xFF6B7280)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Container(
            color: AppColors.background,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(64),
                child: SizedBox(
                  width: 440,
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildLogo(size: 80),
                        const SizedBox(height: 24),
                        _buildHeader(titleSize: 32, subtitleSize: 16),
                        const SizedBox(height: 24),
                        _buildSSOButtons(),
                        const SizedBox(height: 24),
                        _buildDivider(),
                        const SizedBox(height: 24),
                        _buildForm(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBackButton() {
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB), width: 1.5),
          ),
          child: const Icon(Icons.arrow_back_rounded,
              color: Color(0xFF6B7280), size: 20),
        ),
      ),
    );
  }

  Widget _buildLogo({required double size}) {
    return Center(
      child: Image.asset('assets/images/logo.png',
          width: size, height: size, fit: BoxFit.contain),
    );
  }

  Widget _buildHeader(
      {required double titleSize, required double subtitleSize}) {
    return Column(
      children: [
        Text('Welcome to Dyssist!',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: titleSize,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF333333))),
        const SizedBox(height: 8),
        Text(_isSignUp
            ? 'Create an account to get started'
            : 'Log in to continue your journey',
            textAlign: TextAlign.center,
            style:
            TextStyle(fontSize: subtitleSize, color: const Color(0xFF6B7280))),
        const SizedBox(height: 12),
        Container(
          padding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
              color: const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(999)),
          child: Text(_roleLabel,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6366F1))),
        ),
      ],
    );
  }

  Widget _buildSSOButtons() {
    return Column(
      children: [
        // Google SSO
        _SSOButton(
          onTap: _isLoading ? () {} : _handleGoogleLogin,
          backgroundColor: Colors.white,
          borderColor: const Color(0xFFE5E7EB),
          textColor: const Color(0xFF333333),
          label: 'Continue with Google',
          icon: const Icon(Icons.g_mobiledata,
              size: 24, color: Color(0xFF4285F4)),
        ),
        // Apple SSO — commented out until Apple Developer account is set up
        // const SizedBox(height: 12),
        // _SSOButton(
        //   onTap: () {},
        //   backgroundColor: Colors.black,
        //   borderColor: Colors.black,
        //   textColor: Colors.white,
        //   label: 'Continue with Apple',
        //   icon: const Icon(Icons.apple, size: 24, color: Colors.white),
        // ),
      ],
    );
  }

  Widget _buildDivider() {
    return Row(
      children: [
        const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('or',
              style: TextStyle(fontSize: 14, color: Colors.grey[400])),
        ),
        const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
      ],
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Full Name (sign-up only)
        if (_isSignUp) ...[
          _buildLabel('Full Name'),
          const SizedBox(height: 8),
          _buildTextField(
              controller: _nameController,
              hint: 'Enter your full name',
              icon: Icons.person_outline),
          const SizedBox(height: 16),
        ],

        // Email
        _buildLabel('Email'),
        const SizedBox(height: 8),
        _buildTextField(
            controller: _emailController,
            hint: 'your.email@example.com',
            icon: Icons.mail_outline,
            keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 16),

        // Password
        _buildLabel('Password'),
        const SizedBox(height: 8),
        _buildTextField(
          controller: _passwordController,
          hint: _isSignUp ? 'Create a password (min 6 characters)' : 'Enter your password',
          icon: Icons.lock_outline,
          obscureText: !_showPassword,
          suffixIcon: IconButton(
            icon: Icon(
                _showPassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: const Color(0xFF9CA3AF),
                size: 20),
            onPressed: () =>
                setState(() => _showPassword = !_showPassword),
          ),
        ),

        // Confirm Password (sign-up only)
        if (_isSignUp) ...[
          const SizedBox(height: 16),
          _buildLabel('Confirm Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _confirmPasswordController,
            hint: 'Re-enter your password',
            icon: Icons.lock_outline,
            obscureText: !_showConfirmPassword,
            suffixIcon: IconButton(
              icon: Icon(
                  _showConfirmPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: const Color(0xFF9CA3AF),
                  size: 20),
              onPressed: () => setState(
                      () => _showConfirmPassword = !_showConfirmPassword),
            ),
          ),
        ],

        // Forgot password (login only)
        if (!_isSignUp) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () =>
                  Navigator.pushNamed(context, AppRoutes.forgotPassword),
              child: const Text(
                'Forgot Password?',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6366F1),
                ),
              ),
            ),
          ),
        ],

        // Error message
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline,
                    color: Color(0xFFDC2626), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_errorMessage!,
                      style: const TextStyle(
                          color: Color(0xFFDC2626), fontSize: 13)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        _buildSubmitButton(),
        const SizedBox(height: 16),

        // Toggle sign-up / login
        Center(
          child: GestureDetector(
            onTap: () {
              if (_isSignUp) {
                // On register screen → go back to plain login
                setState(() {
                  _isSignUp = false;
                  _errorMessage = null;
                  _confirmPasswordController.clear();
                });
              } else {
                // On login screen → go to role selection for sign-up
                Navigator.pushReplacementNamed(context, AppRoutes.masterEntry);
              }
            },
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                    fontSize: 14, color: Color(0xFF6B7280)),
                children: [
                  TextSpan(
                      text: _isSignUp
                          ? 'Already have an account? '
                          : "Don't have an account? "),
                  TextSpan(
                    text: _isSignUp ? 'Log In' : 'Sign Up',
                    style: const TextStyle(
                        color: Color(0xFF6366F1),
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLabel(String text) {
    return Text(text,
        style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF333333)));
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    TextInputType? keyboardType,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 16, color: Color(0xFF333333)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
        prefixIcon:
        Icon(icon, color: const Color(0xFF9CA3AF), size: 20),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide:
            const BorderSide(color: Color(0xFFE5E7EB), width: 2)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide:
            const BorderSide(color: Color(0xFF6366F1), width: 2)),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: Color(0x666366F1),
              blurRadius: 16,
              offset: Offset(0, 4))
        ],
      ),
      child: ElevatedButton(
        onPressed: _isLoading ? null : _handleSubmit,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
        ),
        child: _isLoading
            ? const SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
                color: Colors.white, strokeWidth: 2))
            : Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _isSignUp ? 'Create Account' : 'Log In',
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward,
                color: Colors.white, size: 20),
          ],
        ),
      ),
    );
  }
}

// ─── SSO Button ───────────────────────────────────────────────────────────────

class _SSOButton extends StatelessWidget {
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;
  final String label;
  final Widget icon;

  const _SSOButton({
    required this.onTap,
    required this.backgroundColor,
    required this.borderColor,
    required this.textColor,
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding:
        const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border.all(color: borderColor, width: 2),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withAlpha(13),
                blurRadius: 3,
                offset: const Offset(0, 1))
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(width: 12),
            Flexible(
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: textColor)),
            ),
          ],
        ),
      ),
    );
  }
}