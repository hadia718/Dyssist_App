import 'package:flutter/material.dart';

import '../../app_router.dart';
import '../../theme/app_theme.dart';

/// Optional onboarding step shown after the child profile is created.
/// The parent can look for a teacher now, or skip and learn independently.
class LinkTeacherOnboardingScreen extends StatelessWidget {
  final VoidCallback onDone;

  const LinkTeacherOnboardingScreen({super.key, required this.onDone});

  Future<void> _browse(BuildContext context) async {
    await Navigator.pushNamed(context, AppRoutes.teacherDirectory);
    onDone();
  }

  @override
  Widget build(BuildContext context) {
    // Back is disabled so the parent cannot return to the child form
    // and create a second profile by accident.
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 448),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE0E7FF),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Text('👩‍🏫', style: TextStyle(fontSize: 36)),
                            ),
                          ),
                          const SizedBox(height: 24),
                          const Text(
                            'Connect with a teacher?',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF333333),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Browse teachers and specialists, see their qualifications, and send a request to connect. Once they accept, you can message each other about your child\'s progress.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              color: Color(0xFF6B7280),
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 32),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () => _browse(context),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF6366F1),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 18),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                                elevation: 0,
                              ),
                              child: const Text('Browse teachers',
                                  style: TextStyle(
                                      fontSize: 16, fontWeight: FontWeight.w600)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: TextButton(
                              onPressed: onDone,
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                              ),
                              child: const Text(
                                'Skip for now, learn independently',
                                style: TextStyle(
                                    fontSize: 15, color: Color(0xFF6B7280)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'You can connect with a teacher at any time from the Messages icon on the parent dashboard.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 12, height: 1.5, color: Color(0xFF9CA3AF)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}