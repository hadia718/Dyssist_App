// lib/screens/assessment/assessment_module_screen.dart

import 'package:flutter/material.dart';
import '../../services/notification_service.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

// ─── Data Models ─────────────────────────────────────────────────────────────

enum _StepType { questionnaire, handwriting, speech }

class _AssessmentStep {
  final String title;
  final _StepType type;
  final String? question;
  final List<String>? options;
  final String? instruction;
  final String? word;

  const _AssessmentStep({
    required this.title,
    required this.type,
    this.question,
    this.options,
    this.instruction,
    this.word,
  });
}

// ─── AssessmentModuleScreen ───────────────────────────────────────────────────

class AssessmentModuleScreen extends StatefulWidget {
  final VoidCallback onBack;

  const AssessmentModuleScreen({super.key, required this.onBack});

  @override
  State<AssessmentModuleScreen> createState() => _AssessmentModuleScreenState();
}

class _AssessmentModuleScreenState extends State<AssessmentModuleScreen> {
  int _currentStep = 0;
  final Map<int, String> _answers = {};
  bool _isRecording = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportStepContext());
  }

  static const List<_AssessmentStep> _steps = [
    _AssessmentStep(
      title: 'Reading Assessment',
      type: _StepType.questionnaire,
      question: 'How often do you find reading difficult?',
      options: ['Never', 'Sometimes', 'Often', 'Always'],
    ),
    _AssessmentStep(
      title: 'Letter Recognition',
      type: _StepType.questionnaire,
      question: 'Do you sometimes confuse letters like b and d?',
      options: ['Never', 'Rarely', 'Sometimes', 'Often'],
    ),
    _AssessmentStep(
      title: 'Handwriting Sample',
      type: _StepType.handwriting,
      instruction:
      'Please write: "The quick brown fox jumps over the lazy dog"',
    ),
    _AssessmentStep(
      title: 'Pronunciation Test',
      type: _StepType.speech,
      instruction: 'Click the microphone and read the word shown',
      word: 'BUTTERFLY',
    ),
  ];

  // ── Helpers ────────────────────────────────────────────────────────────────

  double get _progress => (_currentStep + 1) / _steps.length;

  bool get _canProceed {
    final step = _steps[_currentStep];
    if (step.type == _StepType.questionnaire) {
      return _answers.containsKey(_currentStep);
    }
    return true;
  }

  void _handleNext() {
    if (_currentStep < _steps.length - 1) {
      setState(() => _currentStep++);
      _reportStepContext();
    } else {
      _showCompleteDialog();
    }
  }

  void _reportStepContext() {
    final step = _steps[_currentStep];
    context.read<CompanionController>().updateScreenContext({
      'screen': 'assessment_module',
      'step': _currentStep + 1,
      'totalSteps': _steps.length,
      'stepTitle': step.title,
    });
  }

  void _handlePrevious() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
      _reportStepContext();
    }
  }

  void _handleAnswer(String value) {
    setState(() => _answers[_currentStep] = value);
  }

  void _showCompleteDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('📋 Assessment Complete!',
            style: TextStyle(fontWeight: FontWeight.w700)),
        content: const Text(
          'Results are being analyzed...',
          style: TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              NotificationService.sendAssessmentNotification(
                assessmentType: 'Dyslexia Screening',
                score: 0,
              );
              widget.onBack();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF5F3FF), Color(0xFFEFF6FF), Color(0xFFF0FDF4)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              _Header(
                currentStep: _currentStep,
                totalSteps: _steps.length,
                progress: _progress,
                onBack: widget.onBack,
              ),

              // Step content — animates on step change
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                          begin: const Offset(0.08, 0),
                          end: Offset.zero)
                          .animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_currentStep),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      child: _StepCard(
                        step: _steps[_currentStep],
                        stepIndex: _currentStep,
                        selectedAnswer: _answers[_currentStep],
                        isRecording: _isRecording,
                        onAnswer: _handleAnswer,
                        onToggleRecording: () =>
                            setState(() => _isRecording = !_isRecording),
                      ),
                    ),
                  ),
                ),
              ),

              // Nav buttons
              _NavBar(
                currentStep: _currentStep,
                totalSteps: _steps.length,
                canProceed: _canProceed,
                onPrevious: _handlePrevious,
                onNext: _handleNext,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── _Header ─────────────────────────────────────────────────────────────────

class _Header extends StatefulWidget {
  final int currentStep;
  final int totalSteps;
  final double progress;
  final VoidCallback onBack;

  const _Header({
    required this.currentStep,
    required this.totalSteps,
    required this.progress,
    required this.onBack,
  });

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, -0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Back button
              OutlinedButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                label: const Text('Back to Dashboard'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 20),

              // Title row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '📋 Dyslexia Assessment',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Step ${widget.currentStep + 1} of ${widget.totalSteps}',
                          style: const TextStyle(
                              fontSize: 15, color: Color(0xFF6B7280)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Progress bar
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: widget.progress,
                  minHeight: 12,
                  backgroundColor: const Color(0xFFE5E7EB),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF6366F1)),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── _StepCard ────────────────────────────────────────────────────────────────

class _StepCard extends StatelessWidget {
  final _AssessmentStep step;
  final int stepIndex;
  final String? selectedAnswer;
  final bool isRecording;
  final void Function(String) onAnswer;
  final VoidCallback onToggleRecording;

  const _StepCard({
    required this.step,
    required this.stepIndex,
    required this.selectedAnswer,
    required this.isRecording,
    required this.onAnswer,
    required this.onToggleRecording,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Step title
          Text(
            step.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Color(0xFF333333),
            ),
          ),
          const SizedBox(height: 24),

          // Step-type content
          if (step.type == _StepType.questionnaire)
            _QuestionnaireStep(
              question: step.question!,
              options: step.options!,
              selectedAnswer: selectedAnswer,
              onAnswer: onAnswer,
            ),
          if (step.type == _StepType.handwriting)
            _HandwritingStep(instruction: step.instruction!),
          if (step.type == _StepType.speech)
            _SpeechStep(
              instruction: step.instruction!,
              word: step.word!,
              isRecording: isRecording,
              onToggle: onToggleRecording,
            ),
        ],
      ),
    );
  }
}

// ─── _QuestionnaireStep ───────────────────────────────────────────────────────

class _QuestionnaireStep extends StatelessWidget {
  final String question;
  final List<String> options;
  final String? selectedAnswer;
  final void Function(String) onAnswer;

  const _QuestionnaireStep({
    required this.question,
    required this.options,
    required this.selectedAnswer,
    required this.onAnswer,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          question,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            color: Color(0xFF374151),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        ...options.asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _OptionTile(
            label: entry.value,
            index: entry.key,
            isSelected: selectedAnswer == entry.value,
            onTap: () => onAnswer(entry.value),
          ),
        )),
      ],
    );
  }
}

class _OptionTile extends StatefulWidget {
  final String label;
  final int index;
  final bool isSelected;
  final VoidCallback onTap;

  const _OptionTile({
    required this.label,
    required this.index,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_OptionTile> createState() => _OptionTileState();
}

class _OptionTileState extends State<_OptionTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(-0.1, 0), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    Future.delayed(Duration(milliseconds: widget.index * 80),
            () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? const Color(0xFF6366F1).withValues(alpha: 0.05)
                  : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: widget.isSelected
                    ? const Color(0xFF6366F1)
                    : const Color(0xFFE5E7EB),
                width: 2,
              ),
            ),
            child: Row(
              children: [
                // Radio indicator
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: widget.isSelected
                          ? const Color(0xFF6366F1)
                          : const Color(0xFF9CA3AF),
                      width: 2,
                    ),
                    color: widget.isSelected
                        ? const Color(0xFF6366F1)
                        : Colors.white,
                  ),
                  child: widget.isSelected
                      ? const Icon(Icons.check_rounded,
                      size: 14, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 16),

                // Label
                Expanded(
                  child: Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 18,
                      color: widget.isSelected
                          ? const Color(0xFF6366F1)
                          : const Color(0xFF374151),
                      fontWeight: widget.isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),

                // Check icon
                if (widget.isSelected)
                  const Icon(Icons.check_circle_rounded,
                      size: 22, color: Color(0xFF6366F1)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── _HandwritingStep ─────────────────────────────────────────────────────────

class _HandwritingStep extends StatelessWidget {
  final String instruction;
  const _HandwritingStep({required this.instruction});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          instruction,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            color: Color(0xFF374151),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),

        // Upload zone
        Container(
          width: double.infinity,
          height: 240,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF6366F1).withValues(alpha: 0.3),
              width: 3,
              // Dashed look via strokeAlign not available on border;
              // use a DashedBorder workaround with CustomPaint below
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.upload_rounded,
                  size: 56, color: Color(0xFF6366F1)),
              const SizedBox(height: 12),
              const Text(
                'Upload a photo of your handwriting',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Color(0xFF374151),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {},
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 32, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Choose File',
                    style: TextStyle(fontSize: 16)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Or use a drawing tablet if available',
          style: TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
        ),
      ],
    );
  }
}

// ─── _SpeechStep ─────────────────────────────────────────────────────────────

class _SpeechStep extends StatelessWidget {
  final String instruction;
  final String word;
  final bool isRecording;
  final VoidCallback onToggle;

  const _SpeechStep({
    required this.instruction,
    required this.word,
    required this.isRecording,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          instruction,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            color: Color(0xFF374151),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFDBEAFE), Color(0xFFEDE9FE)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFBFDBFE), width: 3),
          ),
          child: Column(
            children: [
              // Word display
              Text(
                word,
                style: const TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E1B4B),
                  letterSpacing: 6,
                ),
              ),
              const SizedBox(height: 32),

              // Mic button
              GestureDetector(
                onTap: onToggle,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: isRecording
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF6366F1),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (isRecording
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF6366F1))
                            .withValues(alpha: 0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.mic_rounded,
                      size: 44, color: Colors.white),
                ),
              ),
              const SizedBox(height: 20),

              // Status text
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  isRecording
                      ? 'Recording... Click to stop'
                      : 'Click to start recording',
                  key: ValueKey(isRecording),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: isRecording
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF6B7280),
                    fontWeight: isRecording
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── _NavBar ─────────────────────────────────────────────────────────────────

class _NavBar extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final bool canProceed;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  const _NavBar({
    required this.currentStep,
    required this.totalSteps,
    required this.canProceed,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final isLast = currentStep == totalSteps - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Previous
          OutlinedButton(
            onPressed: currentStep == 0 ? null : onPrevious,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                  horizontal: 28, vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Previous',
                style: TextStyle(fontSize: 16)),
          ),

          // Next / Complete
          ElevatedButton(
            onPressed: canProceed ? onNext : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0xFFE5E7EB),
              padding: const EdgeInsets.symmetric(
                  horizontal: 32, vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(
              isLast ? 'Complete' : 'Next',
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}