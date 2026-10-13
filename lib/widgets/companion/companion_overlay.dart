// lib/widgets/companion/companion_overlay.dart
//
// This is the piece that fixes the core limitation called out in the
// brief: today's AI Buddy only exists inside child_dashboard_screen's
// own layout, so it disappears on every other screen.
//
// CompanionOverlay is mounted once, above the Navigator, via
// MaterialApp.builder (see the main.dart wiring notes). It watches the
// current route name and shows/hides itself accordingly — no changes
// needed to any individual screen's own widget tree.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app_router.dart';
import '../../providers/companion_controller.dart';
import 'companion_character.dart';
import 'companion_chat_sheet.dart';
import 'companion_route_observer.dart';

/// Route names where the companion should appear. Everything not in
/// this set (auth, onboarding, parent, teacher, admin, assistive tools,
/// shared screens) stays exactly as it is today — no floating character.
const Set<String> _companionVisibleRoutes = {
  AppRoutes.childDashboard,
  AppRoutes.childActivities,
  AppRoutes.learningModule,
  AppRoutes.fullLearningMap,
  AppRoutes.activityPlayer,
  AppRoutes.patternDetective,
  AppRoutes.wordVines,
  AppRoutes.fillTheBlank,
  AppRoutes.rhymeMatch,
  AppRoutes.oddOneOut,
  AppRoutes.monsterNames,
  AppRoutes.beatYourScore,
  AppRoutes.wordMachine,
  AppRoutes.soundToSpell,
  AppRoutes.starCatcher,
  AppRoutes.soundSmash,
  AppRoutes.soundDetective,
  AppRoutes.letterTrace,
  AppRoutes.readingTime,
  AppRoutes.readingBook,
  // Assessments get the character too, per the brief — "in a lighter,
  // quieter form." Visibility is the same here; if you want it to look
  // different (e.g. smaller, no proactive nudges) during assessments,
  // branch on this route name in the widgets below.
  AppRoutes.assessmentHub,
  AppRoutes.assessmentModule,
  AppRoutes.assessmentComplete,
  AppRoutes.letterWordFun,
  AppRoutes.quickNaming,
  AppRoutes.soundGames,
  AppRoutes.writingQuest,
  AppRoutes.writingResults,
  // Assistive tools — the child may still want to ask for help here,
  // even though these aren't scored activities.
  AppRoutes.assistiveTools,
  AppRoutes.textToSpeech,
  AppRoutes.textReader,
  AppRoutes.speechToText,
  AppRoutes.writingHelper,

};

class CompanionOverlay extends StatefulWidget {
  const CompanionOverlay({super.key});

  @override
  State<CompanionOverlay> createState() => _CompanionOverlayState();
}

class _CompanionOverlayState extends State<CompanionOverlay> {
  bool _wasVisible = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: CompanionRouteObserver.currentRouteName,
      builder: (context, routeName, _) {
        final isVisible =
            routeName != null && _companionVisibleRoutes.contains(routeName);

        // Leaving companion territory entirely (a game/assessment/tool ->
        // parent dashboard, settings, auth, etc.) — clear stale context
        // right here rather than waiting for some future screen to
        // overwrite it. This is a clean, unambiguous moment to reset:
        // unlike switching between two companion screens, there's no new
        // context about to arrive imminently, since the companion isn't
        // shown at all on the destination.
        if (_wasVisible && !isVisible) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              context.read<CompanionController>().clearScreenContext();
            }
          });
        }
        _wasVisible = isVisible;

        if (!isVisible) return const SizedBox.shrink();

        return Consumer<CompanionController>(
          builder: (context, companion, _) {
            return Stack(
              children: [
                if (companion.isChatOpen)
                  Positioned.fill(
                    child: CompanionChatSheet(
                      onClose: companion.closeChat,
                    ),
                  ),
                if (!companion.isChatOpen)
                  Positioned(
                    right: 16,
                    bottom: 24 + MediaQuery.of(context).padding.bottom,
                    child: SafeArea(
                      child: CompanionCharacter(
                        state: companion.animationState,
                        onTap: companion.openChat,
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}