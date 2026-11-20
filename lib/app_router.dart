import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'services/supabase_client.dart';
import 'package:provider/provider.dart';
import 'services/child_service.dart';
import 'providers/companion_controller.dart';
import 'services/auth_service.dart';

import 'screens/admin/admin_dashboard_screen.dart';

// ── Shared screens ─────────────────────────────────────────
import 'screens/shared/notification_screen.dart';
import 'screens/shared/profile_screen.dart';
import 'screens/shared/settings_screen.dart';

// ── Onboarding & Auth screens ──────────────────────────────
import 'screens/onboarding/ftue_screen.dart';
import 'screens/onboarding/master_entry_screen.dart';
import 'screens/onboarding/returning_user_screen.dart';
import 'screens/onboarding/secure_parent_screen.dart';
import 'screens/onboarding/link_teacher_onboarding_screen.dart';
import 'screens/onboarding/set_pin_screen.dart';
import 'screens/onboarding/sso_name_screen.dart';
import 'screens/onboarding/parent_onboarding_screen.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/auth/login_page.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/email_verification_screen.dart';
import 'screens/auth/reset_password_screen.dart';

// ── Child screens ──────────────────────────────────────────
import 'screens/child/child_dashboard_screen.dart';
import 'screens/child/child_activities_screen.dart';
import 'screens/child/learning_module_screen.dart';
import 'screens/child/full_learning_map_screen.dart';
import 'screens/child/activity_player_screen.dart';
import 'screens/child/games/sound_smash_screen.dart';
import 'screens/child/games/sound_detective_screen.dart';
import 'screens/child/games/letter_trace_screen.dart';
import 'screens/child/games/reading_shelf_screen.dart';
import 'screens/child/games/reading_book_screen.dart';
import 'screens/onboarding/child_profile_setup_screen.dart';
import 'screens/child/games/pattern_detective_screen.dart';
import 'screens/child/games/word_vines_screen.dart';
import 'screens/child/games/fill_the_blank_screen.dart';
import 'screens/child/games/rhyme_match_screen.dart';
import 'screens/child/games/odd_one_out_screen.dart';
import 'screens/child/games/monster_names_screen.dart';
import 'screens/child/games/beat_your_score_screen.dart';
import 'screens/child/games/sound_to_spell_screen.dart';
import 'screens/child/games/star_catcher_screen.dart';
import 'screens/child/games/word_machine_screen.dart';

// ── Assessment screens ─────────────────────────────────────
import 'screens/assesment/assessment_hub_screen.dart';
import 'screens/assesment/assessment_module_screen.dart';
import 'screens/assesment/assessment_complete_screen.dart';
import 'screens/assesment/letter_word_fun_screen.dart';
import 'screens/assesment/quick_naming_screen.dart';
import 'screens/assesment/sound_games_screen.dart';
import 'screens/assesment/writing_quest_screen.dart';

// ── Parent screens ─────────────────────────────────────────
import 'screens/parent/parent_dashboard_screen.dart';
import 'screens/parent/parent_dashboard_detailed.dart';
import 'screens/parent/parent_side_nav.dart';
import 'screens/parent/activities_report_screen.dart';
import 'screens/parent/teacher_directory_screen.dart';
import 'screens/shared/chat_room_screen.dart';
import 'services/messaging_service.dart';

// ── Assistive Tools screens ────────────────────────────────
import 'screens/assistive/assistive_tools_screen.dart';
import 'screens/assistive/text_to_speech_screen.dart';
import 'screens/assistive/text_reader_screen.dart';
import 'screens/assistive/speech_to_text_screen.dart';
import 'screens/assistive/writing_helper_screen.dart';

// ── Teacher screens ─────────────────────────────────────────
import 'screens/teacher/teacher_dashboard_screen.dart';


import 'screens/onboarding/teacher_onboarding_screen.dart';

import 'screens/teacher/teacher_profile_screen.dart';
import 'screens/teacher/teacher_settings_screen.dart';
import 'screens/teacher/create_assignment_screen.dart';
import 'screens/teacher/assignment_details_screen.dart';
import 'widgets/assignments_detail_view.dart';
import 'screens/teacher/submissions_tracker_screen.dart';
import 'screens/teacher/student_work_screen.dart';
import 'screens/teacher/student_history_screen.dart';


import 'services/assessment_models.dart';

// ============================================================
//  AppRoutes — named route constants
// ============================================================

class AppRoutes {
  AppRoutes._();

  // Onboarding
  static const String ftue               = '/';
  static const String masterEntry        = '/master-entry';
  static const String returningUser      = '/returning-user';

  // Auth
  static const String auth               = '/auth';
  static const String loginPage          = '/login';
  static const String ssoNameCollection  = '/sso-name';
  static const String forgotPassword     = '/forgot-password';
  static const String emailVerification  = '/email-verification';
  static const String resetPassword      = '/reset-password';
  static const String secureParent       = '/secure-parent';
  static const String setPin             = '/set-pin';
  static const String linkTeacher        = '/onboarding/link-teacher';

  // Onboarding flows
  static const String parentOnboarding   = '/parent-onboarding';
  static const String childProfileSetup  = '/child-profile-setup';
  static const String teacherOnboarding  = '/teacher-onboarding';

  // Child role
  static const String childDashboard         = '/child/dashboard';
  static const String childActivities        = '/child/activities';
  static const String learningModule         = '/child/learning-module';
  static const String fullLearningMap        = '/child/learning-map';
  static const String activityPlayer         = '/child/activity-player';
  static const String patternDetective       = '/child/games/pattern-detective';
  static const String wordVines              = '/child/games/word-vines';
  static const String fillTheBlank           = '/child/games/fill-the-blank';
  static const String rhymeMatch             = '/child/games/rhyme-match';
  static const String oddOneOut              = '/child/games/odd-one-out';
  static const String monsterNames           = '/child/monster-names';
  static const String beatYourScore          = '/child/beat-your-score';
  static const String wordMachine             = '/child/word-machine';
  static const String soundToSpell            = '/child/sound-to-spell';
  static const String starCatcher             = '/child/star-catcher';
  static const String soundSmash             = '/child/games/sound-smash';
  static const String soundDetective         = '/child/games/sound-detective';
  static const String letterTrace            = '/child/games/letter-trace';
  static const String readingTime            = '/child/games/reading-time';
  static const String readingBook            = '/child/games/reading-time/book';

  // Parent role
  static const String parentDashboard        = '/parent/dashboard';
  static const String parentDashboardDetail  = '/parent/dashboard-detail';
  static const String progressDashboard      = '/parent/progress';
  static const String activitiesReport       = '/parent/activities-report';
  static const String parentAssignments      = '/parent/assignments';
  static const String parentSideNav          = '/parent/side-nav';

  // Teacher role
  static const String teacherDashboard       = '/teacher/dashboard';
  static const String teacherChat            = '/teacher/chat';
  static const String teacherChatRoom        = '/teacher/chat-room';
  static const String teacherInbox           = '/teacher/inbox';
  static const String teacherConsultation    = '/teacher/consultation';
  static const String teacherDirectory       = '/teacher/directory';
  static const String teacherProfile         = '/teacher/profile';
  static const String teacherSettings        = '/teacher/settings';
  static const String createAssignment       = '/teacher/create-assignment';
  static const String assignmentDetails      = '/teacher/assignment-details';
  static const String assignmentsDetailView  = '/teacher/assignments-detail';
  static const String submissionsTracker     = '/teacher/submissions';
  static const String studentWork            = '/teacher/student-work';
  static const String studentHistory         = '/teacher/student-history';
  static const String broadcastCompose       = '/teacher/broadcast';

  // Admin role
  static const String adminDashboard         = '/admin/dashboard';

  // Assessment
  static const String assessmentHub          = '/assessment/hub';
  static const String assessmentModule       = '/assessment/module';
  static const String assessmentComplete     = '/assessment/complete';
  static const String letterWordFun          = '/assessment/letter-word';
  static const String phonicsComplete        = '/assessment/phonics-complete';
  static const String quickNaming            = '/assessment/quick-naming';
  static const String soundGames             = '/assessment/sound-games';
  static const String writingQuest           = '/assessment/writing-quest';
  static const String writingResults         = '/assessment/writing-results';

  // Assistive tools
  static const String assistiveTools         = '/assistive-tools';
  static const String textToSpeech           = '/tools/tts';
  static const String textReader             = '/tools/text-reader';
  static const String speechToText           = '/tools/stt';
  static const String writingHelper          = '/tools/writing-helper';

  // Shared
  static const String notifications          = '/notifications';
  static const String profile                = '/profile';
  static const String settings               = '/settings';

  // ── activities.code -> route ──────────────────────────────────────
  //
  // The Recommendation Engine names the activity it suggests by its
  // `activities.code` — the same value the games register themselves under.
  // This is the one place that code is turned into something navigable, so
  // a recommendation card doesn't need to know how any game is launched.
  static const Map<String, String> _activityRoutes = {
    'sound_smash':       soundSmash,
    'sound_detective':   soundDetective,
    'letter_trace':      letterTrace,
    'reading_time':      readingTime,
    'pattern_detective': patternDetective,
    'word_vines':        wordVines,
    'fill_the_blank':    fillTheBlank,
    'rhyme_match':       rhymeMatch,
    'odd_one_out':       oddOneOut,
    'monster_names':     monsterNames,
    'beat_your_score':   beatYourScore,
    'word_machine':      wordMachine,
    'sound_to_spell':    soundToSpell,
    'sight_word_flash':  starCatcher,
  };

  /// The route for an activity code, or null when nothing plays it.
  static String? routeForActivity(String? activityCode) =>
      activityCode == null ? null : _activityRoutes[activityCode];

  /// Opens the activity an engine recommended. Returns false when the code
  /// has no screen — the caller then leaves its button out rather than
  /// offering a dead end.
  static bool openActivity(
    BuildContext context,
    String? activityCode, {
    String? childId,
  }) {
    final route = routeForActivity(activityCode);
    if (route == null) return false;
    Navigator.pushNamed(
      context,
      route,
      arguments: {'childId': childId ?? ''},
    );
    return true;
  }
}

// ============================================================
//  AppRouter — route generator
// ============================================================

class AppRouter {

  /// Games, activities and assessments keep their own designed colours, so
  /// they always get the light theme whatever colour theme is chosen.
  static bool _isActivityRoute(String? name) {
    if (name == null) return false;
    return name.startsWith('/child/games/') ||
        name.startsWith('/assessment/') ||
        name == AppRoutes.activityPlayer ||
        name == AppRoutes.learningModule ||
        AppRoutes._activityRoutes.containsValue(name);
  }

  static bool _gameNeedsChildId(RouteSettings settings) {
    final name = settings.name ?? '';
    if (!name.startsWith('/child/games/')) return false;
    final raw = settings.arguments;
    final args = raw is Map ? raw : const {};
    if (args['_childResolved'] == true) return false;
    return (args['childId']?.toString() ?? '').isEmpty;
  }

  static Route<dynamic> generateRoute(RouteSettings settings) {
    if (_gameNeedsChildId(settings)) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => _ChildIdGate(settings: settings),
      );
    }
    final route = _generateRoute(settings);
    if (_isActivityRoute(settings.name) && route is MaterialPageRoute) {
      return MaterialPageRoute(
        settings: settings,
        builder: (context) => Theme(
          data: AppTheme.getLight(
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily ??
                  'OpenDyslexic'),
          child: Builder(builder: route.builder),
        ),
      );
    }
    return route;
  }

  static Route<dynamic> _generateRoute(RouteSettings settings) {
    final args = settings.arguments as Map<String, dynamic>? ?? {};

    switch (settings.name) {

    // ── Onboarding ──────────────────────────────────────────

      case AppRoutes.ftue:
        return _route(const FtueScreen(), settings);

      case AppRoutes.masterEntry:
        return _route(const MasterEntryScreen(), settings);

      case AppRoutes.returningUser:
        return _route(const ReturningUserScreen(), settings);

      case AppRoutes.patternDetective:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => PatternDetectiveScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.wordVines:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => WordVinesScreen(
            childId: args['childId'] as String? ?? '',
          ),
        );

      case AppRoutes.fillTheBlank:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => FillTheBlankScreen(
            childId: (args is Map ? args['childId'] as String? : null) ?? '',
          ),
        );

      case AppRoutes.rhymeMatch:
        final args = settings.arguments as Map<String, dynamic>?;
        final childId = args?['childId'] as String? ?? '';
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => RhymeMatchScreen(childId: childId),
        );

      case AppRoutes.oddOneOut:
        final args = settings.arguments as Map<String, dynamic>?;
        final childId = args?['childId'] as String? ?? '';
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => OddOneOutScreen(childId: childId),
        );
      case AppRoutes.monsterNames:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => MonsterNamesScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.beatYourScore:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => BeatYourScoreScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.wordMachine:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => WordMachineScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.soundToSpell:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => SoundToSpellScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.starCatcher:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => StarCatcherScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pop(context),
          ),
        );

    // ── Auth ────────────────────────────────────────────────

      case AppRoutes.loginPage:
        return _route(
          LoginPage(
            onRoleSelect: args['onRoleSelect'] as void Function(String),
          ),
          settings,
        );

      case AppRoutes.auth:
        return _route(
          AuthScreen(
            role: args?['role'] as String?,
            initialSignUp: args?['isSignUp'] as bool? ?? false,
            onAuthenticate: args?['onAuthenticate'] as void Function(bool, Map<String, dynamic>?)?
                ?? (_, __) {},
          ),
          settings,
        );

      case AppRoutes.forgotPassword:
        return _route(const ForgotPasswordScreen(), settings);

      case AppRoutes.resetPassword:
        return _route(const ResetPasswordScreen(), settings);

      case AppRoutes.emailVerification:
        return _route(
          EmailVerificationScreen(
            email: args['email'] as String? ?? '',
            role: args['role'] as String? ?? 'parent',
            password: args['password'] as String?,
          ),
          settings,
        );

      case AppRoutes.ssoNameCollection:
        return _route(
          SSONameScreen(
            role: args['role'] as String? ?? 'parent',
            onComplete: args['onComplete'] as void Function(String),
          ),
          settings,
        );

      case AppRoutes.secureParent:
        return _route(
          SecureParentScreen(
            onSetPIN: args['onSetPIN'] as VoidCallback,
            onSkip: args['onSkip'] as VoidCallback,
          ),
          settings,
        );

      case AppRoutes.setPin:
        return _route(
          SetPinScreen(
            onComplete: args['onComplete'] as VoidCallback,
          ),
          settings,
        );

      case AppRoutes.parentOnboarding:
        return _route(
          ParentOnboardingScreen(
            registrationData: args['registrationData'] as Map<String, dynamic>?,
            onComplete: args['onComplete'] as void Function(ParentProfile)?
                ?? (_) {},
          ),
          settings,
        );

    // ── Onboarding placeholders ──────────────────────────────

      case AppRoutes.linkTeacher:
        return _route(
          LinkTeacherOnboardingScreen(
            onDone: args['onDone'] as VoidCallback,
          ),
          settings,
        );

      case AppRoutes.childProfileSetup:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) {
            // A parent must have a PIN before reaching the hub.
            Future<void> goToHub() async {
              bool hasPin = true;
              try {
                hasPin = await supabase.rpc('has_parent_pin') as bool;
              } catch (_) {}
              if (!context.mounted) return;
              if (hasPin) {
                Navigator.pushNamedAndRemoveUntil(
                    context, AppRoutes.returningUser, (r) => false);
              } else {
                Navigator.pushNamed(
                  context,
                  AppRoutes.setPin,
                  arguments: {
                    'onComplete': () => Navigator.pushNamedAndRemoveUntil(
                        context, AppRoutes.returningUser, (r) => false),
                  },
                );
              }
            }

            return ChildProfileSetupScreen(
              // Optional step: look for a teacher (or skip), then carry on
              // exactly as before.
              onComplete: () => Navigator.pushNamed(
                context,
                AppRoutes.linkTeacher,
                arguments: {'onDone': goToHub},
              ),
            );
          },
        );

      case AppRoutes.teacherOnboarding:
        final toArgs = settings.arguments as Map<String, dynamic>?;
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => TeacherOnboardingScreen(
            registrationData: toArgs?['registrationData'] as Map<String, dynamic>?,
            onComplete: (_) => Navigator.pushNamedAndRemoveUntil(
              context, AppRoutes.teacherDashboard, (_) => false,
            ),
          ),
        );

    // ── Child (LIVE) ─────────────────────────────────────────

      case AppRoutes.childDashboard:
        return MaterialPageRoute(
            settings: settings,
            builder: (context) => ChildDashboardScreen(
              onLogout: () => Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.returningUser,
                    (route) => false,
              ),
              onSwitchToParentDashboard: () => Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.parentDashboard,
                    (route) => false,
              ),
            )
        );

      case AppRoutes.childActivities:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => ChildActivitiesScreen(
            onBack: () => Navigator.pop(context),
            onSelectActivity: (activity) {
              final childId = args['childId'] as String? ?? '';
              if (activity.id == 100) {
                Navigator.pushNamed(context, AppRoutes.monsterNames);
                return;
              }
              if (activity.id == 101) {
                Navigator.pushNamed(context, AppRoutes.beatYourScore);
                return;
              }
              if (activity.id == 102) {
                Navigator.pushNamed(context, AppRoutes.wordMachine);
                return;
              }
              if (activity.id == 103) {
                Navigator.pushNamed(context, AppRoutes.soundToSpell);
                return;
              }
              if (activity.id == 104) {
                Navigator.pushNamed(context, AppRoutes.starCatcher);
                return;
              }
              if (activity.id == 22 || activity.title == 'Sound Smash') {
                Navigator.pushNamed(context, AppRoutes.soundSmash,
                    arguments: {'childId': childId});
                return;
              }
              if (activity.title == 'Letter Trace') {
                Navigator.pushNamed(context, AppRoutes.letterTrace,
                    arguments: {'childId': childId});
                return;
              }
              if (activity.id == 23 || activity.title == 'Reading Time') {
                Navigator.pushNamed(context, AppRoutes.readingTime,
                    arguments: {'childId': childId});
                return;
              }
              Navigator.pushNamed(
                context,
                AppRoutes.activityPlayer,
                arguments: {
                  'activity': ActivityData(
                    id: activity.id,
                    title: activity.title,
                    emoji: activity.emoji,
                    points: activity.points,
                  ),
                },
              );
            },
            selectedCategory: args['selectedCategory'] as String?,
          ),
        );
      case AppRoutes.learningModule:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => LearningModuleScreen(
            onBack: () => Navigator.pop(context),
            onPointsEarned: (points) {},
          ),
        );

      case AppRoutes.fullLearningMap:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => FullLearningMapScreen(
            onBack: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.soundSmash:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => SoundSmashScreen(
            childId: args['childId'] as String? ?? '',
          ),
        );

      case AppRoutes.soundDetective:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => SoundDetectiveScreen(
            childId: args['childId'] as String? ?? '',
          ),
        );

      case AppRoutes.letterTrace:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => LetterTraceScreen(
            childId: args['childId'] as String? ?? '',
          ),
        );

      case AppRoutes.readingTime:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => ReadingShelfScreen(
            childId: args['childId'] as String? ?? '',
          ),
        );

      case AppRoutes.readingBook:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => ReadingBookScreen(
            childId: args['childId'] as String? ?? '',
            bookId: args['bookId'] as String? ?? '',
            bookTitle: args['bookTitle'] as String? ?? '',
            levelNumber: (args['levelNumber'] as num?)?.toInt() ?? 1,
          ),
        );

      case AppRoutes.activityPlayer:
        final activityArg = args['activity'];

        final int activityId = (activityArg is ActivityData)
            ? activityArg.id
            : ((activityArg as dynamic)?.id as int? ?? 0);

        final String activityTitle = (activityArg is ActivityData)
            ? activityArg.title
            : ((activityArg as dynamic)?.title as String? ?? 'Activity');

        final String activityEmoji = (activityArg is ActivityData)
            ? activityArg.emoji
            : ((activityArg as dynamic)?.emoji as String? ?? '🎮');

        final int activityPoints = (activityArg is ActivityData)
            ? activityArg.points
            : ((activityArg as dynamic)?.points as int? ?? 50);

        return MaterialPageRoute(
          settings: settings,
          builder: (context) => ActivityPlayerScreen(
            activity: ActivityData(
              id: activityId,
              title: activityTitle,
              emoji: activityEmoji,
              points: activityPoints,
            ),
            onClose: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.childDashboard,
                      (route) => false,
                );
              }
            },
            onComplete: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.childDashboard,
                  (route) => false,
              arguments: {'initialTab': 'map'},
            ),
          ),
        );

    // ── Parent ───────────────────────────────────────────────

      case AppRoutes.parentDashboard:
        return _route(const ParentDashboardScreen(), settings);

      case AppRoutes.parentDashboardDetail:
        return _route(const ParentDashboardDetailed(), settings);

      case AppRoutes.activitiesReport:
        return _route(const ActivitiesReportScreen(), settings);

      case AppRoutes.parentAssignments:                       // <-- add this block
        final aArgs = settings.arguments as Map<String, dynamic>? ?? {};
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => AssignmentsDetailView(
            onBack: () => Navigator.pop(context),
            childId: aArgs['childId']?.toString(),
            childName: aArgs['childName']?.toString(),
            initialAssignmentId: aArgs['assignmentId']?.toString(),
          ),
        );

      case AppRoutes.parentSideNav:

      case AppRoutes.parentSideNav:
        return PageRouteBuilder(
          settings: settings,
          opaque: false,
          barrierColor: Colors.transparent,
          pageBuilder: (_, __, ___) => const ParentSideNav(),
        );

      case AppRoutes.teacherDirectory:
        return _route(const TeacherDirectoryScreen(), settings);

      case AppRoutes.teacherConsultation:
        return MaterialPageRoute(
          builder: (context) => ChatRoomScreen(
            link: args['link'] as ChatLink,
            onBack: () => Navigator.pop(context),
          ),
          settings: settings,
        );

    // ── Teacher placeholders ─────────────────────────────────

      case AppRoutes.teacherDashboard:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => TeacherDashboardScreen(
            onLogout: () async {
              try {
                await authService.signOut();
              } catch (_) {
                // Still leave the screen below.
              }
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.auth,
                  (route) => false,
                );
              }
            },
          ),
        );

      case AppRoutes.teacherChat:
        return _placeholder('Teacher Chat', settings);



      case AppRoutes.teacherProfile:
        return _route(const TeacherProfileScreen(), settings);

      case AppRoutes.teacherSettings:
        return _route(const TeacherSettingsScreen(), settings);

      case AppRoutes.createAssignment:
        return _route(const CreateAssignmentScreen(), settings);

      case AppRoutes.assignmentDetails:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => AssignmentDetailsScreen(
            onBack: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.submissionsTracker:
        final subArgs = settings.arguments as Map<String, dynamic>;
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => SubmissionsTrackerScreen(
            assignment: SubmissionsAssignment(
              id: (subArgs['id'] as num? ?? 0).toInt(),
              title: subArgs['title'] as String? ?? '',
              group: subArgs['group'] as String? ?? '',
              dueDate: subArgs['dueDate'] as String? ?? '',
              totalStudents: (subArgs['totalStudents'] as num? ?? 0).toInt(),
            ),
            onBack: () => Navigator.pop(context),
            onSelectStudent: (StudentSubmission student) {
              Navigator.pushNamed(
                context,
                AppRoutes.studentWork,
                arguments: {
                  'studentName': student.name,
                  'studentAvatar': student.avatar,
                  'assignmentTitle': subArgs['title'],
                  'assignmentDueDate': subArgs['dueDate'],
                  'score': student.score,
                  'maxScore': student.maxScore,
                },
              );
            },
          ),
        );

      case AppRoutes.studentWork:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => StudentWorkScreen(
            studentName: args['studentName'] as String? ?? '',
            studentAvatar: args['studentAvatar'] as String? ?? '😊',
            turnedIn: args['turnedIn'] as bool? ?? false,
            submittedAt: args['submittedAt'] as String?,
            score: (args['score'] as num?)?.toInt(),
            maxScore: (args['maxScore'] as num?)?.toInt(),
            assignmentTitle: args['assignmentTitle'] as String?,
            assignmentDueDate: args['assignmentDueDate'] as String?,
            onBack: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.studentHistory:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => StudentHistoryScreen(
            studentId:     args['studentId']?.toString() ?? '',
            studentName:   args['studentName'] as String? ?? '',
            studentAvatar: args['studentAvatar'] as String? ?? '😊',
            studentAge:    (args['studentAge'] as num? ?? 0).toInt(),
            studentGrade:  (args['studentGrade'] as num? ?? 0).toInt(),
            onBack: () => Navigator.pop(context),
          ),
        );



    // ── Admin (LIVE) ─────────────────────────────────────────

      case AppRoutes.adminDashboard:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => AdminDashboardScreen(
            onLogout: () async {
              await authService.signOut();

              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.auth,
                      (route) => false,
                );
              }
            },
          ),
        );

    // ── Assessment (LIVE) ────────────────────────────────────

      case AppRoutes.assessmentHub:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => AssessmentHubScreen(
            onBack: () => Navigator.pop(context),
            onSelectQuest: (questType) {
              switch (questType) {
                case QuestType.writing:
                  Navigator.pushNamed(context, AppRoutes.writingQuest);
                  break;
                case QuestType.sound:
                  Navigator.pushNamed(context, AppRoutes.soundGames);
                  break;
                case QuestType.reading:
                  Navigator.pushNamed(context, AppRoutes.letterWordFun);
                  break;
                case QuestType.naming:
                  Navigator.pushNamed(context, AppRoutes.quickNaming);
                  break;
              }
            },
          ),
        );

      case AppRoutes.assessmentModule:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => AssessmentModuleScreen(
            onBack: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.assessmentComplete:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => AssessmentCompleteScreen(
            score: args['score'] as ScoreResult?,
            results: args['results'] as List<AssessmentResult>?,
            questions: args['questions'] as List<AssessmentQuestion>?,
            childName: args['childName'] as String? ?? 'Child',
            childAge: (args['childAge'] as num?)?.toInt(),
            onReturnHome: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.childDashboard,
                  (route) => false,
            ),
          ),
        );

      case AppRoutes.letterWordFun:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => LetterWordFunScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pushNamed(
              context,
              AppRoutes.assessmentComplete,
            ),
          ),
        );

      case AppRoutes.quickNaming:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => QuickNamingScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pushNamed(
              context,
              AppRoutes.assessmentComplete,
            ),
          ),
        );

      case AppRoutes.soundGames:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => SoundGamesScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pushNamed(
              context,
              AppRoutes.assessmentComplete,
            ),
          ),
        );

      case AppRoutes.writingQuest:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => WritingQuestScreen(
            onBack: () => Navigator.pop(context),
            onComplete: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.childDashboard,
                  (route) => false,
            ),
          ),
        );

    // ── Assistive Tools (LIVE) ───────────────────────────────

      case AppRoutes.assistiveTools:
      case '/tools':
        return _route(const AssistiveToolsScreen(), settings);

      case AppRoutes.textToSpeech:
      // Speech to Text hands its text over to be read aloud.
        final ttsArgs = settings.arguments;
        return _route(
          TextToSpeechScreen(
            initialText: ttsArgs is Map ? ttsArgs['text'] as String? : null,
          ),
          settings,
        );

      case AppRoutes.textReader:
        return _route(const TextReaderScreen(), settings);

      case AppRoutes.speechToText:
        return _route(const SpeechToTextScreen(), settings);

      case AppRoutes.writingHelper:
        return _route(const WritingHelperScreen(), settings);

    // ── Shared ───────────────────────────────────────────────

      case AppRoutes.notifications:
        return _route(const NotificationScreen(), settings);

      case AppRoutes.profile:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => ProfileScreen(
            onBack: () => Navigator.pop(context),
          ),
        );

      case AppRoutes.settings:
        return MaterialPageRoute(
          settings: settings,
          builder: (context) => SettingsScreen(
            onBack: () => Navigator.pop(context),
          ),
        );

      default:
        final routeName = settings.name ?? '';
        if (routeName.contains('error=') ||
            routeName.contains('access_token=') ||
            routeName.contains('refresh_token=') ||
            routeName.contains('login-callback')) {
          return _route(const FtueScreen(), settings);
        }
        return _notFound(settings);
    }
  }

  // ── Helpers ────────────────────────────────────────────────

  static MaterialPageRoute _route(Widget screen, RouteSettings s) =>
      MaterialPageRoute(builder: (_) => screen, settings: s);

  static MaterialPageRoute _placeholder(String name, RouteSettings s) =>
      MaterialPageRoute(
        settings: s,
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(name)),
          body: Center(
            child: Text(
              '🚧 $name\n(not yet converted)',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, color: Colors.grey),
            ),
          ),
        ),
      );

  static MaterialPageRoute _notFound(RouteSettings s) =>
      MaterialPageRoute(
        builder: (_) => Scaffold(
          body: Center(
            child: Text(
              'Route not found: ${s.name}',
              style: const TextStyle(fontSize: 16, color: Colors.red),
            ),
          ),
        ),
      );
}

class _ChildIdGate extends StatefulWidget {
  final RouteSettings settings;
  const _ChildIdGate({required this.settings});
  @override
  State<_ChildIdGate> createState() => _ChildIdGateState();
}

class _ChildIdGateState extends State<_ChildIdGate> {
  late final Future<String> _future = _resolve();

  Future<String> _resolve() async {
    final child = await childService.ensureCurrentChild();
    final id = child?['id']?.toString() ?? '';
    if (id.isNotEmpty && mounted) {
      context.read<CompanionController>().setChildId(id);
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final raw = widget.settings.arguments;
        final args = <String, dynamic>{
          if (raw is Map) ...Map<String, dynamic>.from(raw),
          'childId': snap.data ?? '',
          '_childResolved': true,
        };
        final route = AppRouter.generateRoute(
            RouteSettings(name: widget.settings.name, arguments: args));
        if (route is MaterialPageRoute) return route.builder(context);
        return const SizedBox.shrink();
      },
    );
  }
}