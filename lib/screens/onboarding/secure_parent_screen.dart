import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class SecureParentScreen extends StatelessWidget {
  final VoidCallback onSetPIN;
  final VoidCallback onSkip;

  const SecureParentScreen({
    super.key,
    required this.onSetPIN,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                        // Lock icon circle
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3E8FF), // purple-100
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.lock_outline,
                            size: 32,
                            color: Color(0xFF8B5CF6),
                          ),
                        ),
                        const SizedBox(height: 24),
      
                        // Heading
                        const Text(
                          'Protect Parent Dashboard',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333),
                          ),
                        ),
                        const SizedBox(height: 12),
      
                        // Subtitle
                        const Text(
                          'Add a PIN so only you can access the Parent Dashboard',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: Color(0xFF6B7280),
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 32),
      
                        // Set PIN button
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: onSetPIN,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF8B5CF6),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                              ),
                              elevation: 0,
                            ),
                            child: const Text(
                              'Yes, Set a PIN →',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
      
                        // Skip button
                        TextButton(
                          onPressed: onSkip,
                          child: const Text(
                            'Skip for Now',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF6B7280),
                            ),
                          ),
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
    );
  }
}