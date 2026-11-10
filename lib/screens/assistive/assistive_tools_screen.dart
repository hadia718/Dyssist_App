import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_router.dart';
import '../../providers/companion_controller.dart';

import '../../theme/themed_colors.dart';
class _Tool {
  final String name;
  final String description;
  final IconData icon;
  final Color gradientFrom;
  final Color gradientTo;
  final String route;

  const _Tool({
    required this.name,
    required this.description,
    required this.icon,
    required this.gradientFrom,
    required this.gradientTo,
    required this.route,
  });
}

class AssistiveToolsScreen extends StatefulWidget {
  const AssistiveToolsScreen({super.key});

  @override
  State<AssistiveToolsScreen> createState() => _AssistiveToolsScreenState();
}

class _AssistiveToolsScreenState extends State<AssistiveToolsScreen> {
  static const _tools = [
    _Tool(
      name: 'Text Reader',
      description: 'Listen to any text read aloud with highlighting',
      icon: Icons.volume_up_outlined,
      gradientFrom: Color(0xFF6366F1),
      gradientTo: Color(0xFF4F46E5),
      route: AppRoutes.textReader,
    ),
    _Tool(
      name: 'Writing Helper',
      description: 'Get suggestions and corrections as you write',
      icon: Icons.description_outlined,
      gradientFrom: Color(0xFF10B981),
      gradientTo: Color(0xFF059669),
      route: AppRoutes.writingHelper,
    ),
    _Tool(
      name: 'Speech to Text',
      description: 'Speak your answers instead of typing',
      icon: Icons.mic_outlined,
      gradientFrom: Color(0xFF8B5CF6),
      gradientTo: Color(0xFF7C3AED),
      route: AppRoutes.speechToText,
    ),
    _Tool(
      name: 'Text to Speech',
      description: 'Hear any text read out loud to you',
      icon: Icons.record_voice_over_outlined,
      gradientFrom: Color(0xFFEC4899),
      gradientTo: Color(0xFFDB2777),
      route: AppRoutes.textToSpeech,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CompanionController>().updateScreenContext({
          'screen': 'assistive_tools_hub',
          'description':
          'Child is browsing the Assistive Tools menu (Text Reader, Writing Helper, Speech to Text, Text to Speech).',
        });
      }
    });
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              ThemedColors.bg(const Color(0xFFE8F4FD)),
              ThemedColors.bg(const Color(0xFFF3E8FF)),
              ThemedColors.bg(const Color(0xFFD6F8E8)),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: SingleChildScrollView(
                  padding:
                  const EdgeInsets.fromLTRB(16, 24, 16, 40),
                  child: Column(
                    children: [
                      Text(
                        'Pick a tool to help you learn better! 🌟',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 16,
                            color: ThemedColors.fg(const Color(0xFF6B7280)),
                            height: 1.6),
                      ),
                      const SizedBox(height: 24),
                      ..._tools.map((tool) => Padding(
                        padding:
                        const EdgeInsets.only(bottom: 16),
                        child: _toolCard(context, tool),
                      )),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white).withOpacity(0.95),
        border: Border(
            bottom: BorderSide(
                color: ThemedColors.line(const Color(0xFFE2E8F0)).withOpacity(0.6))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back,
                color: ThemedColors.fg(const Color(0xFF8B5CF6)), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('🛠️ My Toolbox',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TOOL CARD
  // ─────────────────────────────────────────
  Widget _toolCard(BuildContext context, _Tool tool) {
    return Container(
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(const Color(0xFF8B5CF6)).withOpacity(0.2),
              blurRadius: 24,
              offset: const Offset(0, 8)),
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              // Icon container
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [tool.gradientFrom, tool.gradientTo],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                        color: tool.gradientFrom.withOpacity(0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 8))
                  ],
                ),
                child: Icon(tool.icon,
                    color: ThemedColors.fg(Colors.white), size: 40),
              ),
              const SizedBox(width: 16),
              // Text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tool.name,
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF333333)),
                            height: 1.4)),
                    const SizedBox(height: 8),
                    Text(tool.description,
                        style: TextStyle(
                            fontSize: 14,
                            color: ThemedColors.fg(const Color(0xFF6B7280)),
                            height: 1.6)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Try it now button
          GestureDetector(
            onTap: () =>
                Navigator.pushNamed(context, tool.route),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [tool.gradientFrom, tool.gradientTo],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text('TRY IT NOW',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(Colors.white))),
              ),
            ),
          ),
        ],
      ),
    );
  }
}