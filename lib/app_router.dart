import 'package:flutter/material.dart';

// ── Converted screens ──────────────────────────────────────
import 'screens/onboarding/ftue_screen.dart';
import 'screens/onboarding/master_entry_screen.dart';
import 'screens/onboarding/returning_user_screen.dart';
import 'screens/onboarding/secure_parent_screen.dart';
import 'screens/onboarding/set_pin_screen.dart';
import 'screens/onboarding/sso_name_screen.dart';
import 'screens/onboarding/parent_onboarding_screen.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/auth/login_page.dart';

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
  static const String secureParent       = '/secure-parent';
  static const String setPin             = '/set-pin';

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

  // Parent role
  static const String parentDashboard        = '/parent/dashboard';
  static const String parentDashboardDetail  = '/parent/dashboard-detail';
  static const String progressDashboard      = '/parent/progress';
  static const String activitiesReport       = '/parent/activities-report';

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
  static const String quickNaming            = '/assessment/quick-naming';
  static const String soundGames             = '/assessment/sound-games';
  static const String writingQuest           = '/assessment/writing-quest';

  // Assistive tools
  static const String assistiveTools         = '/tools';
  static const String textToSpeech           = '/tools/tts';
  static const String textReader             = '/tools/text-reader';
  static const String speechToText           = '/tools/stt';
  static const String writingHelper          = '/tools/writing-helper';

  // Shared
  static const String notifications          = '/notifications';
  static const String profile                = '/profile';
  static const String settings               = '/settings';
}

// ============================================================
//  AppRouter — route generator
// ============================================================
class AppRouter {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    final args = settings.arguments as Map<String, dynamic>? ?? {};

    switch (settings.name) {

    // ── Onboarding ──────────────────────────────────────────

      case AppRoutes.ftue:
        return _route(const FtueScreen(), settings);

      case AppRoutes.masterEntry:
        return _route(const MasterEntryScreen(), settings);

      case AppRoutes.returningUser:
        return _route(const ReturningUserScreen(), settings);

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
            role: args['role'] as String? ?? 'parent',
            onAuthenticate: args['onAuthenticate']
            as void Function(bool, Map<String, dynamic>?),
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
            onComplete: args['onComplete'] as void Function(ParentProfile),
          ),
          settings,
        );

    // ── Not yet converted ────────────────────────────────────

      case AppRoutes.childProfileSetup:
        return _placeholder('Child Profile Setup', settings);

      case AppRoutes.teacherOnboarding:
        return _placeholder('Teacher Onboarding', settings);

      case AppRoutes.childDashboard:
        return _placeholder('Child Dashboard', settings);

      case AppRoutes.childActivities:
        return _placeholder('Child Activities', settings);

      case AppRoutes.learningModule:
        return _placeholder('Learning Module', settings);

      case AppRoutes.fullLearningMap:
        return _placeholder('Learning Map', settings);

      case AppRoutes.activityPlayer:
        return _placeholder('Activity Player', settings);

      case AppRoutes.parentDashboard:
        return _placeholder('Parent Dashboard', settings);

      case AppRoutes.parentDashboardDetail:
        return _placeholder('Parent Dashboard Detail', settings);

      case AppRoutes.progressDashboard:
        return _placeholder('Progress Dashboard', settings);

      case AppRoutes.activitiesReport:
        return _placeholder('Activities Report', settings);

      case AppRoutes.teacherDashboard:
        return _placeholder('Teacher Dashboard', settings);

      case AppRoutes.teacherChat:
        return _placeholder('Teacher Chat', settings);

      case AppRoutes.teacherChatRoom:
        return _placeholder('Teacher Chat Room', settings);

      case AppRoutes.teacherInbox:
        return _placeholder('Teacher Inbox', settings);

      case AppRoutes.teacherConsultation:
        return _placeholder('Teacher Consultation', settings);

      case AppRoutes.teacherDirectory:
        return _placeholder('Teacher Directory', settings);

      case AppRoutes.teacherProfile:
        return _placeholder('Teacher Profile', settings);

      case AppRoutes.teacherSettings:
        return _placeholder('Teacher Settings', settings);

      case AppRoutes.createAssignment:
        return _placeholder('Create Assignment', settings);

      case AppRoutes.assignmentDetails:
        return _placeholder('Assignment Details', settings);

      case AppRoutes.assignmentsDetailView:
        return _placeholder('Assignments Detail View', settings);

      case AppRoutes.submissionsTracker:
        return _placeholder('Submissions Tracker', settings);

      case AppRoutes.studentWork:
        return _placeholder('Student Work', settings);

      case AppRoutes.studentHistory:
        return _placeholder('Student History', settings);

      case AppRoutes.broadcastCompose:
        return _placeholder('Broadcast Compose', settings);

      case AppRoutes.adminDashboard:
        return _placeholder('Admin Dashboard', settings);

      case AppRoutes.assessmentHub:
        return _placeholder('Assessment Hub', settings);

      case AppRoutes.assessmentModule:
        return _placeholder('Assessment Module', settings);

      case AppRoutes.assessmentComplete:
        return _placeholder('Assessment Complete', settings);

      case AppRoutes.letterWordFun:
        return _placeholder('Letter Word Fun', settings);

      case AppRoutes.quickNaming:
        return _placeholder('Quick Naming', settings);

      case AppRoutes.soundGames:
        return _placeholder('Sound Games', settings);

      case AppRoutes.writingQuest:
        return _placeholder('Writing Quest', settings);

      case AppRoutes.assistiveTools:
        return _placeholder('Assistive Tools', settings);

      case AppRoutes.textToSpeech:
        return _placeholder('Text to Speech', settings);

      case AppRoutes.textReader:
        return _placeholder('Text Reader', settings);

      case AppRoutes.speechToText:
        return _placeholder('Speech to Text', settings);

      case AppRoutes.writingHelper:
        return _placeholder('Writing Helper', settings);

      case AppRoutes.notifications:
        return _placeholder('Notifications', settings);

      case AppRoutes.profile:
        return _placeholder('Profile', settings);

      case AppRoutes.settings:
        return _placeholder('Settings', settings);

      default:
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