import 'package:flutter/material.dart';
import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:file_picker/file_picker.dart';
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import '../../widgets/child_side_nav.dart';
//import '../../widgets/ai_helper_chat.dart';
import '../../widgets/success_modal.dart';
import '../../widgets/learning_path_preview.dart';
import '../../widgets/learn_tab.dart';
import '../../widgets/map_tab.dart';
import '../../widgets/rewards_tab.dart';
import '../../widgets/profile_tab.dart';
import '../../widgets/audio_settings_sheet.dart';
import '../shared/notification_screen.dart';
import '../shared/profile_screen.dart';
import '../shared/settings_screen.dart';
import '../../services/child_service.dart';
import '../../services/child_preferences_service.dart';
import '../../services/word_audio_service.dart';
import '../../services/tts_service.dart';
import '../../services/child_dashboard_service.dart';
import '../../services/achievement_service.dart';
import '../../services/recommendation_api_service.dart';
import '../../services/teacher_assignment_service.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../../providers/accessibility_provider.dart';
import '../teacher/assignment_details_screen.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

import '../../theme/themed_colors.dart';
class ChildDashboardScreen extends StatefulWidget {
  final VoidCallback onLogout;
  final VoidCallback? onSwitchToParentDashboard;

  const ChildDashboardScreen({
    super.key,
    required this.onLogout,
    this.onSwitchToParentDashboard,
  });

  @override
  State<ChildDashboardScreen> createState() => _ChildDashboardScreenState();
}

class _ChildDashboardScreenState extends State<ChildDashboardScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  String _currentView = 'home';
  bool _isMobileMenuOpen = false;
  bool _isSidebarCollapsed = true;
  //bool _isAIChatOpen = false;
  bool _showSuccessModal = false;
  bool _showPinSheet = false;
  String _pin = '';
  String _pinError = '';
  bool _hasParentPin = false; // false = no PIN set (skip verification)
  bool _pinLoaded = false;
  String _selectedCategory = 'All';

  int _level = 1;
  int _points = 0;
  int _streak = 0;
  double _levelProgress = 0;
  int _pointsToNextLevel = ChildDashboardService.pointsPerLevel;
  int _activitiesThisWeek = 0;
  int _learningMinutesThisWeek = 0;
  List<bool> _activeWeekDays = const <bool>[false, false, false, false, false, false, false];
  List<ChildAchievement> _achievements = const [];
  List<AchievementProgress> _achievementProgress = const [];
  bool _restoringChild = true;

  /// The child's current suggestion, read from the cache the backend wrote
  /// when they last finished a session. Opening this screen reads it; it
  /// never triggers a recompute.
  Recommendation? _recommendation;

  /// Teacher-assigned games not played yet, oldest first. The first one is
  /// Today's Challenge; with none, the challenge comes from [_recommendation].
  List<TeacherAssignment> _teacherAssignments = const [];

  /// Games finished today, so a recommended game shows as done.
  Set<String> _playedToday = const {};
  bool _recommendationLoading = true;

  /// The assignment whose work is being uploaded, if any.
  String? _submittingId;

  /// Which Today's Challenge tab is open: 0 = Challenge, 1 = Assignments.
  /// Null until the child taps one (see [_buildAssignmentsCard]).
  int? _challengeTab;

  String get _childId => childService.currentChild?['id']?.toString() ?? '';

  late AnimationController _floatController1;
  late AnimationController _floatController2;
  late Animation<double> _floatAnim1;
  late Animation<double> _floatAnim2;

  // A getter so the colours follow the current theme.
  List<Map<String, dynamic>> get _categories => [
    {'id': 1, 'name': 'Writing', 'emoji': '✏️', 'color': ThemedColors.bg(const Color(0xFFD6E9F8))},
    {'id': 2, 'name': 'Letters', 'emoji': '🔤', 'color': ThemedColors.bg(const Color(0xFFE8D6F8))},
    {'id': 3, 'name': 'Sounds', 'emoji': '🎵', 'color': ThemedColors.bg(const Color(0xFFF8E6D6))},
    {'id': 4, 'name': 'Reading', 'emoji': '📚', 'color': ThemedColors.bg(const Color(0xFFD6F8E8))},
    {'id': 5, 'name': 'Games', 'emoji': '🎨', 'color': ThemedColors.bg(const Color(0xFFF8D6E8))},
  ];

  @override
  void initState() {
    super.initState();
    // The child's own display/audio preferences apply from here on.
    WidgetsBinding.instance.addPostFrameCallback(
            (_) => AccessibilityProvider.instance.enterChildMode(_childId));
    _floatController1 = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _floatController2 = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat(reverse: true);
    _floatAnim1 = Tween<double>(begin: 0, end: -20).animate(
      CurvedAnimation(parent: _floatController1, curve: Curves.easeInOut),
    );
    _floatAnim2 = Tween<double>(begin: 0, end: 20).animate(
      CurvedAnimation(parent: _floatController2, curve: Curves.easeInOut),
    );
    _loadParentPin();
    final childId = childService.currentChild?['id']?.toString();
    if (childId != null) {
      context.read<CompanionController>().setChildId(childId);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reportDashboardContext();
    });
    WidgetsBinding.instance.addObserver(this);
    _initializeDashboard();
  }

  // Human-readable blurb per tab so the companion can answer
  // "what is this" / "where am I" without guessing.
  static const Map<String, String> _tabDescriptions = {
    'home':    'Child is on the dashboard home tab - the main landing screen '
        'with quick links to activities, streak/points, and recent progress.',
    'map':     'Child is viewing the learning map tab - a visual path of '
        'stations/levels showing what\'s completed, current, and locked.',
    'learn':   'Child is on the learn tab - browsing learning activities and '
        'games grouped by category (Writing, Letters, Sounds, Reading, Games).',
    'rewards': 'Child is on the rewards tab - viewing points, badges, and '
        'streaks earned so far.',
    'profile': 'Child is on the profile tab - where they can see and edit '
        'their name, avatar, and profile picture.',
  };

  void _reportDashboardContext() {
    if (!mounted) return;
    context.read<CompanionController>().updateScreenContext({
      'screen': 'child_dashboard',
      'tab': _currentView,
      'description': _tabDescriptions[_currentView] ??
          'Child is on the main dashboard/home screen.',
    });
  }

  Future<void> _initializeDashboard() async {
    await childService.ensureCurrentChild();
    final childId = _childId;
    if (childId.isNotEmpty) {
      final prefs = await ChildPreferencesService.load(childId);
      await WordAudioService.setVolume(prefs.effectsVolume);
      // Speed comes from Audio Settings (the same three speeds as the
      // Text to Speech tool).
      await AccessibilityProvider.instance.enterChildMode(childId);
      TtsService.applyChildPreferences(
        rate: AccessibilityProvider.instance.childPrefs.ttsRate,
        volume: prefs.effectsVolume,
      );
    }
    if (!mounted) return;
    setState(() => _restoringChild = false);
    _startLiveUpdates();
    await _refreshDashboard();
  }

  Future<void> _refreshDashboard({bool silent = false}) async {
    final childId = _childId;
    if (childId.isEmpty) {
      if (mounted) setState(() => _recommendationLoading = false);
      return;
    }

    if (!silent && mounted) setState(() => _recommendationLoading = true);

    // Persist any newly-earned badges first, then calculate the dashboard so
    // their real bonus Star-Shards are included immediately.
    await AchievementService.evaluateAndSync(childId);

    final results = await Future.wait<dynamic>([
      ChildDashboardService.fetchStats(childId),
      AchievementService.fetchEarned(childId),
      AchievementService.fetchProgress(childId),
      RecommendationApiService.fetch(childId),
      TeacherAssignmentService.pendingForChild(childId),
      _loadPlayedToday(childId),
    ]);

    if (!mounted) return;
    final stats = results[0] as ChildDashboardStats;
    setState(() {
      _level = stats.level;
      _points = stats.totalPoints;
      _streak = stats.streak;
      _levelProgress = stats.levelProgress;
      _pointsToNextLevel = stats.pointsToNextLevel;
      _activitiesThisWeek = stats.activitiesThisWeek;
      _learningMinutesThisWeek = stats.learningMinutesThisWeek;
      _activeWeekDays = stats.activeWeekDays;
      _achievements = results[1] as List<ChildAchievement>;
      _achievementProgress = results[2] as List<AchievementProgress>;
      _recommendation = results[3] as Recommendation?;
      _teacherAssignments = results[4] as List<TeacherAssignment>;
      _playedToday = results[5] as Set<String>;
      _recommendationLoading = false;
    });
  }

  ChildAchievement? get _unclaimedAchievement {
    for (final achievement in _achievements.reversed) {
      if (!achievement.isClaimed) return achievement;
    }
    return null;
  }

  Future<void> _claimAchievement(ChildAchievement achievement) async {
    await AchievementService.claim(
      _childId,
      achievement.definition.code,
    );
    if (mounted) await _refreshDashboard();
  }

  Future<Set<String>> _loadPlayedToday(String childId) async {
    try {
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final rows = await supabase
          .from('activity_sessions')
          .select('activities!inner(code)')
          .eq('child_id', childId)
          .gte('completed_at', startOfDay.toUtc().toIso8601String());
      return {
        for (final r in List<Map<String, dynamic>>.from(rows))
          if ((r['activities'] as Map?)?['code'] != null)
            (r['activities'] as Map)['code'].toString(),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _loadParentPin() async {
    try {
      if (authService.currentUser == null) {
        setState(() => _pinLoaded = true);
        return;
      }
      final has = await supabase.rpc('has_parent_pin') as bool;
      if (mounted) {
        setState(() {
          _hasParentPin = has;
          _pinLoaded = true;
        });
      }
    } catch (_) {
      // Fail closed: if we can't tell, require the PIN sheet.
      if (mounted) {
        setState(() {
          _hasParentPin = true;
          _pinLoaded = true;
        });
      }
    }
  }

  // ── Live updates ─────────────────────────────────────────────────────
  Timer? _liveTimer;
  Timer? _liveDebounce;
  RealtimeChannel? _liveChannel;

  void _startLiveUpdates() {
    _liveTimer?.cancel();
    _liveTimer = Timer.periodic(
        const Duration(seconds: 60), (_) => _autoRefresh());
    _subscribeLive();
  }

  void _subscribeLive() {
    final childId = _childId;
    if (childId.isEmpty) return;
    try {
      _liveChannel?.unsubscribe();
      final filter = PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'child_id',
        value: childId,
      );
      var ch = supabase.channel('child-live-$childId');
      for (final table in const [
        'activity_sessions',
        'child_achievements',
        'child_recommendations',
      ]) {
        ch = ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          filter: filter,
          callback: (_) => _scheduleLiveRefresh(),
        );
      }
      _liveChannel = ch.subscribe();
    } catch (e) {
      debugPrint('[Dashboard] live listener failed (timer still works): $e');
    }
  }

  void _scheduleLiveRefresh() {
    _liveDebounce?.cancel();
    _liveDebounce = Timer(const Duration(seconds: 2), _autoRefresh);
  }

  void _autoRefresh() {
    if (!mounted || _recommendationLoading) return;
    // A game or another screen is open on top: don't refresh behind it.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _refreshDashboard(silent: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _autoRefresh();
  }

  @override
  // after
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _liveTimer?.cancel();
    _liveDebounce?.cancel();
    _liveChannel?.unsubscribe();
    _floatController1.dispose();
    _floatController2.dispose();
    super.dispose();
  }

  void _handleTabChange(String newView) {
    if (newView == 'assessment') {
      Navigator.pushNamed(context, AppRoutes.assessmentHub)
          .then((_) { if (mounted) _refreshDashboard(); });
      return;
    }
    if (newView == 'learning') {
      Navigator.pushNamed(context, AppRoutes.learningModule)
          .then((_) { if (mounted) _refreshDashboard(); });
      return;
    }
    if (newView == 'tools') {
      Navigator.pushNamed(context, AppRoutes.assistiveTools)
          .then((_) { if (mounted) _refreshDashboard(); });
      return;
    }
    if (newView == 'audio') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => AudioSettingsSheet(
            onBack: () => Navigator.pop(ctx),
          ),
        ),
      ).then((_) { if (mounted) _refreshDashboard(); });
      return;
    }
    setState(() => _currentView = newView);
    _reportDashboardContext();
  }

  void _showLevelInfo() {
    final progressPercent = (_levelProgress * 100).round();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Text('📊', style: TextStyle(fontSize: 26)),
            const SizedBox(width: 10),
            Expanded(child: Text('Level $_level Progress')),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You have $_points star-shards.',
                  style: const TextStyle(fontSize: 15, color: Color(0xFF4B5563))),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: _levelProgress.clamp(0.0, 1.0).toDouble(),
                  minHeight: 14,
                  backgroundColor: const Color(0xFFE5E7EB),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF8B5CF6)),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text('$progressPercent% complete',
                      style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                  Text('$_pointsToNextLevel to Level ${_level + 1}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6366F1))),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Every 500 star-shards unlocks the next profile level. This profile level is separate from the hidden learning difficulty used inside activities.',
                style: TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Got it')),
        ],
      ),
    );
  }

  void _showShardInfo() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Text('⭐', style: TextStyle(fontSize: 26)),
            SizedBox(width: 10),
            Expanded(child: Text('Star-Shards')),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You currently have $_points star-shards.',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
              const SizedBox(height: 12),
              const Text(
                'Star-shards are earned from completed learning activities. They build your profile level and show your overall learning activity in Dyssist.',
                style: TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Got it')),
        ],
      ),
    );
  }

  void _showStreakInfo() {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Text('🔥', style: TextStyle(fontSize: 26)),
            const SizedBox(width: 10),
            Expanded(child: Text('$_streak Day Streak')),
          ],
        ),
        content: SizedBox(
          width: 430,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Complete at least one learning activity on a day to light up that day.',
                style: TextStyle(fontSize: 14, height: 1.45, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (index) {
                  final active = index < _activeWeekDays.length && _activeWeekDays[index];
                  // Shrinks the day dots when seven don't fit across.
                  return Expanded(
                    child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: active ? const Color(0xFFFFE5DC) : const Color(0xFFF3F4F6),
                          border: Border.all(
                            color: active ? const Color(0xFFF97316) : const Color(0xFFD1D5DB),
                            width: 2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(active ? '🔥' : '○',
                            style: TextStyle(fontSize: active ? 18 : 16, color: const Color(0xFF9CA3AF))),
                      ),
                      const SizedBox(height: 6),
                      Text(labels[index],
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                              color: active ? const Color(0xFFF97316) : const Color(0xFF9CA3AF))),
                    ],
                    ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 18),
              Text(
                _streak == 0
                    ? 'Opening the app alone does not start a streak. Finish one activity today and your streak will become 1.'
                    : 'Keep completing at least one activity each day to continue your streak.',
                style: const TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Got it')),
        ],
      ),
    );
  }

  Future<void> _handlePinInput(String digit) async {
    if (_pin.length >= 4) return;
    setState(() {
      _pin += digit;
      _pinError = '';
    });
    if (_pin.length < 4) return;

    final entered = _pin;
    String result;
    try {
      result = await supabase
          .rpc('verify_parent_pin', params: {'p_pin': entered}) as String;
    } catch (_) {
      result = 'error';
    }
    if (!mounted) return;

    if (result == 'ok') {
      setState(() {
        _showPinSheet = false;
        _pin = '';
        _pinError = '';
      });
      widget.onSwitchToParentDashboard?.call();
    } else {
      setState(() {
        _pinError = result == 'locked'
            ? 'Too many tries. Please wait a few minutes.'
            : result == 'error'
            ? 'Something went wrong. Try again.'
            : 'Incorrect PIN. Try again.';
        _pin = '';
      });
    }
  }

  void _handlePinDelete() {
    if (_pin.isNotEmpty) {
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
        _pinError = '';
      });
    }
  }

  void _handlePinClear() {
    setState(() {
      _pin = '';
      _pinError = '';
    });
  }

  Future<void> _handleSystemBack() async {
    if (_showPinSheet) {
      setState(() {
        _showPinSheet = false;
        _pin = '';
        _pinError = '';
      });
      return;
    }
    if (_showSuccessModal) {
      setState(() => _showSuccessModal = false);
      return;
    }
    if (_isMobileMenuOpen) {
      setState(() => _isMobileMenuOpen = false);
      return;
    }
    if (_currentView != 'home') {
      _handleTabChange('home');
      return;
    }
    final leave = await AppNav.confirm(
      context,
      title: 'Close Dyssist?',
      message: 'Do you want to close the app?',
      confirmLabel: 'Close app',
      cancelLabel: 'Stay',
    );
    if (leave && mounted) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleSystemBack();
      },
      child: _buildDashboard(context),
    );
  }

  Widget _buildDashboard(BuildContext context) {
    if (_restoringChild) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // Full-screen views (no bottom nav)
    if (_currentView == 'assessment') {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Assessment Hub', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _handleTabChange('home'),
                child: const Text('Back to Home'),
              ),
            ],
          ),
        ),
      );
    }

    if (_currentView == 'learning') {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Learning Module', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              ElevatedButton(
                onPressed: () => _handleTabChange('home'),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      );
    }

    if (_currentView == 'tools') {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Assistive Tools'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _handleTabChange('home'),
          ),
        ),
        body: const Center(child: Text('Assistive Tools Library')),
      );
    }

    if (_currentView == 'assignments') {
      return AssignmentDetailsScreen(
        onBack: () => setState(() => _currentView = 'home'),
      );
    }

    if (_currentView == 'audio') {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Audio Settings'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _handleTabChange('home'),
          ),
        ),
        body: const Center(child: Text('Audio Settings Sheet')),
      );
    }

    if (_currentView == 'progress') {
      return Scaffold(
        appBar: AppBar(
          title: const Text('My Progress'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _handleTabChange('home'),
          ),
        ),
        body: const Center(child: Text('Progress Dashboard')),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Background gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  ThemedColors.bg(const Color(0xFFF3E8FF)),
                  ThemedColors.bg(const Color(0xFFE8F4FD)),
                  ThemedColors.bg(const Color(0xFFD6F8E8)),
                ],
              ),
            ),
          ),

          // Floating background elements
          _buildFloatingElements(),

          // Main content
          SafeArea(
            child: Column(
              children: [
                // Header (home only)
                if (_currentView == 'home') _buildHeader(),

                // Tab content
                Expanded(
                  child: _buildTabContent(),
                ),

                // Bottom nav
                _buildBottomNav(),
              ],
            ),
          ),

          // Side nav drawer
          if (_isMobileMenuOpen)
            ChildSideNav(
              isOpen: _isMobileMenuOpen,
              onClose: () => setState(() => _isMobileMenuOpen = false),
              currentView: _currentView,
              onNavigate: _handleTabChange,
              onLogout: widget.onLogout,
              userName: childService.currentChild?['name']?.toString() ?? 'Learner',
              level: _level,
              points: _points,
              streak: _streak,
              onSwitchToParentDashboard: widget.onSwitchToParentDashboard,
              onOpenAIChat: () => context.read<CompanionController>().openChat(),
            ),

          // AI Chat overlay
          /*if (_isAIChatOpen)
            AIHelperChat(
              isOpen: _isAIChatOpen,
              onClose: () => setState(() => _isAIChatOpen = false),
            ),*/

          // Success modal
          if (_showSuccessModal)
            SuccessModal(
              isOpen: _showSuccessModal,
              onClose: () => setState(() => _showSuccessModal = false),
              type: 'activity-complete',
              title: 'Great Job!',
              message: 'You completed the activity!',
              pointsEarned: 50,
            ),

          // PIN sheet
          if (_showPinSheet) _buildPinSheetOverlay(),


        ],
      ),
    );
  }

  Widget _buildFloatingElements() {
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            AnimatedBuilder(
              animation: _floatAnim1,
              builder: (context, child) => Positioned(
                top: 40 + _floatAnim1.value,
                left: 40,
                child: const Opacity(
                  opacity: 0.2,
                  child: Text('⭐', style: TextStyle(fontSize: 36)),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _floatAnim2,
              builder: (context, child) => Positioned(
                top: 128 + _floatAnim2.value,
                right: 80,
                child: const Opacity(
                  opacity: 0.2,
                  child: Text('🌟', style: TextStyle(fontSize: 28)),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _floatAnim1,
              builder: (context, child) => Positioned(
                bottom: 160 + _floatAnim1.value,
                left: 80,
                child: const Opacity(
                  opacity: 0.15,
                  child: Text('📖', style: TextStyle(fontSize: 44)),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _floatAnim2,
              builder: (context, child) => Positioned(
                top: 256 + _floatAnim2.value,
                right: 40,
                child: const Opacity(
                  opacity: 0.15,
                  child: Text('🎨', style: TextStyle(fontSize: 36)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white).withOpacity(0.95),
        border: Border(
          bottom: BorderSide(color: ThemedColors.line(Colors.grey).withOpacity(0.2)),
        ),
      ),
      child: Row(
        children: [
          // Hamburger menu
          GestureDetector(
            onTap: () => setState(() => _isMobileMenuOpen = true),
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              child: Icon(Icons.menu, color: ThemedColors.fg(const Color(0xFF8B5CF6)), size: 28),
            ),
          ),

          // Logo
          Expanded(
            child: Center(
              child: ShaderMask(
                shaderCallback: (bounds) => LinearGradient(
                  colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6)), ThemedColors.bg(const Color(0xFFEC4899))],
                ).createShader(bounds),
                child: Text(
                  'Dyssist',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(Colors.white),
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
          ),

          // Right icons
          Row(
            children: [
              // Audio
              GestureDetector(
                onTap: () => _handleTabChange('audio'),
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  child: Icon(Icons.volume_up, color: ThemedColors.fg(const Color(0xFF8B5CF6)), size: 24),
                ),
              ),
              const SizedBox(width: 4),

              // Parent Gate
              GestureDetector(
                onTap: () {
                  if (!_pinLoaded) return; // wait until PIN is fetched
                  if (!_hasParentPin) {
                    // No PIN yet: a parent must create one from the profile screen.
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'Ask a parent to set up the Parent PIN first.'),
                      ),
                    );
                  } else {
                    setState(() => _showPinSheet = true);
                  }
                },
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 20),
                      Text('Parents', style: TextStyle(fontSize: 8, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),

              // Avatar
              GestureDetector(
                onTap: () => _handleTabChange('profile'),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFD6F8E8)),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: ThemedColors.bg(const Color(0xFF8B5CF6)).withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _getAvatarEmoji(childService.currentChild?['avatar'] ?? 'dino'),
                    style: const TextStyle(fontSize: 24),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getAvatarEmoji(String avatarId) {
    const emojis = {
      'dino': '🦕',
      'robot': '🤖',
      'cat': '🐱',
      'rocket': '🚀',
    };
    return emojis[avatarId] ?? '🦕';
  }

  Widget _buildTabContent() {
    switch (_currentView) {
      case 'home':
        return _buildHomeTab();
      case 'map':
        return _buildMapTab();
      case 'learn':
        return _buildLearnTab();
      case 'rewards':
        return _buildRewardsTab();
      case 'profile':
        return _buildProfileTab();
      default:
        return _buildHomeTab();
    }
  }

  Widget _buildHomeTab() {
    return RefreshIndicator(
        onRefresh: _refreshDashboard,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          child: Column(
            children: [
              // Greeting card
          _buildGreetingCard(),
          const SizedBox(height: 16),

          // Today's Assignments
          _buildAssignmentsCard(),
          const SizedBox(height: 24),

          // Learning Path
          _buildLearningPathSection(),
          const SizedBox(height: 24),

          // Explore All Activities
          _buildExploreCard(),
          const SizedBox(height: 24),

          // Quick Play & Helper
          _buildQuickPlaySection(),
            ],
          ),
        ));
  }

  Widget _buildGreetingCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white).withOpacity(0.85),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(const Color(0xFF8B5CF6)).withOpacity(0.2),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(color: ThemedColors.line(Colors.white).withOpacity(0.8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Good morning, ${childService.currentChild?['name']?.toString() ?? 'Learner'}! 👋',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InkWell(
                      onTap: _showLevelInfo,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('Level $_level',
                            style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      ),
                    ),
                    Text(' • ', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    InkWell(
                      onTap: _showShardInfo,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '⭐ ${_points.toString()} star-shards',
                          style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFFFACC15)), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Streak badge
          GestureDetector(
            onTap: _showStreakInfo,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ThemedColors.bg(const Color(0xFFFFF5F0)), ThemedColors.bg(const Color(0xFFFFE5DC))],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: ThemedColors.line(const Color(0xFFF97316)), width: 2),
                boxShadow: [
                  BoxShadow(
                    color: ThemedColors.bg(const Color(0xFFF97316)).withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(Icons.local_fire_department, color: ThemedColors.fg(const Color(0xFFF97316)), size: 20),
                  const SizedBox(width: 4),
                  Text(
                    '$_streak',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFFF97316)),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text('✨', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Today's Challenge, in the original card layout: a short list of games,
  /// a completed count, a progress bar and a start button.
  ///
  /// The list used to be fixed copy ("Read 3 short stories, 60%"). It is now
  /// the teacher's assigned games first, then the Recommendation Engine's
  /// games for this child. No percentages: those are a grown-up's numbers
  /// and live on the parent dashboard next to the "Why?" button.
  Widget _buildAssignmentsCard() {
    final items = _todaysChallenges();
    final challenges = items.where((c) => !c.isAssignment).toList();
    final assignments = items.where((c) => c.isAssignment).toList();

    // Until the child taps a tab, open on Assignments when the teacher has
    // set something (that is what they are most likely here for), otherwise
    // on Challenge.
    final showAssignments = (_challengeTab ?? (assignments.isNotEmpty ? 1 : 0)) == 1;
    final shown = showAssignments ? assignments : challenges;
    final done = shown.where((c) => c.isDone).length;
    final nextChallenge = challenges.where((c) => !c.isDone).firstOrNull;
    final nextAssignment = assignments.where((c) => !c.isDone).firstOrNull;

    return Container(
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white).withOpacity(0.85),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.2),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left accent bar
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFF6366F1)),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
              ),
            ),

            // Main content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Today's Challenge \u{1F3C6}",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF333333)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Challenge (left) / Assignments (right). One list and one
                    // start button at a time, so nothing is squeezed and the
                    // child only has one thing to look at.
                    _challengeTabSwitch(
                      showingAssignments: showAssignments,
                      assignmentCount: assignments.length,
                    ),
                    const SizedBox(height: 16),

                    if (_recommendationLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        ),
                      )
                    else if (shown.isEmpty)
                      Text(
                        showAssignments
                            ? 'No assignments from your teacher right now \u{1F389}'
                            : _suggestionHeadline(_recommendation),
                        style: TextStyle(
                            fontSize: 16, color: ThemedColors.fg(const Color(0xFF374151)), height: 1.5),
                      )
                    else ...[
                        for (var i = 0; i < shown.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          _buildAssignmentItem(shown[i]),
                        ],
                        const SizedBox(height: 16),

                        // Progress text
                        Text(
                          '$done/${shown.length} completed',
                          style: TextStyle(
                            fontSize: 14,
                            color: ThemedColors.fg(const Color(0xFF6B7280)),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),

                        // Progress bar
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: done / shown.length,
                            minHeight: 12,
                            backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              ThemedColors.bg(const Color(0xFF6366F1)),
                            ),
                          ),
                        ),
                      ],

                    // One full-width start button for whichever tab is open.
                    // The Assignments tab has nothing to start when empty.
                    if (!_recommendationLoading &&
                        (!showAssignments || nextAssignment != null)) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: _startButton(
                          label: showAssignments
                              ? 'START ASSIGNMENT'
                              : (nextChallenge == null
                              ? 'PICK A GAME'
                              : 'START CHALLENGE'),
                          colors: [
                            ThemedColors.bg(const Color(0xFF6366F1)),
                            ThemedColors.bg(const Color(0xFF4F46E5)),
                          ],
                          onTap: () {
                            if (showAssignments) {
                              _startChallenge(nextAssignment!);
                            } else if (nextChallenge == null) {
                              _handleTabChange('learn');
                            } else {
                              _startChallenge(nextChallenge);
                            }
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A Today's Challenge start button.
  Widget _startButton({
    required String label,
    required List<Color> colors,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              color: ThemedColors.fg(Colors.white),
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  /// The Challenge | Assignments switch at the top of Today's Challenge.
  /// Challenge (made by the app) is on the left, Assignments (set by the
  /// teacher) on the right. Labels shrink to fit rather than overflow, and
  /// the badge tells the child something is waiting on the other tab.
  Widget _challengeTabSwitch({
    required bool showingAssignments,
    required int assignmentCount,
  }) {
    const indigo = Color(0xFF6366F1);

    Widget tab({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      int badge = 0,
    }) {
      final textColor = selected
          ? ThemedColors.fg(Colors.white)
          : ThemedColors.fg(const Color(0xFF4B5563));
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: badge > 0 ? '$label, $badge waiting' : label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? ThemedColors.bg(indigo) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    if (badge > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        constraints:
                        const BoxConstraints(minWidth: 20, minHeight: 20),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? ThemedColors.bg(Colors.white)
                              : ThemedColors.bg(indigo),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$badge',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? ThemedColors.fg(indigo)
                                : ThemedColors.fg(Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFEEF0FF)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          tab(
            label: 'Challenge',
            selected: !showingAssignments,
            onTap: () => setState(() => _challengeTab = 0),
          ),
          const SizedBox(width: 4),
          tab(
            label: 'Assignments',
            selected: showingAssignments,
            badge: assignmentCount,
            onTap: () => setState(() => _challengeTab = 1),
          ),
        ],
      ),
    );
  }

  /// One game row, same shape as the original assignment rows. Tapping it
  /// starts that game.
  Widget _buildAssignmentItem(_Challenge c) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => c.assignment != null
          ? _showAssignmentDetails(c)
          : _startChallenge(c),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•', style: TextStyle(color: ThemedColors.fg(const Color(0xFF6366F1)), fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.label,
                        style: TextStyle(fontSize: 16, color: ThemedColors.fg(const Color(0xFF333333)), fontWeight: FontWeight.w500),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      c.isDone
                          ? 'Done ✓'
                          : (c.assignment != null ? 'View details' : 'To do'),
                      style: TextStyle(
                        fontSize: 14,
                        color: c.isDone ? ThemedColors.fg(const Color(0xFF10B981)) : ThemedColors.fg(const Color(0xFF6366F1)),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  c.subtitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                ),

              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _materialButton(String label, Color bg, Color fg, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
      ),
    );
  }

  Widget _detailRow(String icon, String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(icon, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        color: ThemedColors.fg(const Color(0xFF6B7280)))),
                const SizedBox(height: 2),
                Text(value,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: valueColor ??
                            ThemedColors.fg(const Color(0xFF333333)))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Everything the teacher set for one assignment, with the button that
  /// starts it. Reads from the already-loaded TeacherAssignment.
  /// Everything the teacher set for one assignment, with the button that
  /// starts it. Reads from the already-loaded TeacherAssignment.
  /// For hand-in assignments the sheet stays open while the child picks a
  /// file, then asks "Are you sure?" before uploading.
  Future<void> _showAssignmentDetails(_Challenge c) async {
    final a = c.assignment;
    if (a == null) return;
    final fmt = DateFormat('EEE, MMM d, y');
    final assigned = fmt.format(a.createdAt.toLocal());
    final due = a.dueDate;
    final deadline = due == null
        ? 'No deadline'
        : '${fmt.format(due)}${a.isOverdue ? '  (overdue)' : ''}';

    // Upload state lives for as long as the sheet is open.
    PlatformFile? picked;
    bool sending = false;
    String? uploadError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ThemedColors.bg(Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(builder: (ctx, setSheet) {
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ThemedColors.bg(const Color(0xFFD1D5DB)),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    a.displayTitle,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _detailRow('📅', 'Assigned', assigned),
                  _detailRow(
                    '⏰',
                    'Deadline',
                    deadline,
                    valueColor: a.isOverdue
                        ? ThemedColors.fg(const Color(0xFFDC2626))
                        : null,
                  ),
                  if (a.teacherName != null && a.teacherName!.isNotEmpty)
                    _detailRow('👩‍🏫', 'From', a.teacherName!),
                  _detailRow('⭐', 'Points',
                      a.points != null ? '${a.points} points' : 'No points set'),
                  _detailRow(
                    '📝',
                    "Teacher's note",
                    a.note ?? 'No note from your teacher',
                  ),
                  if (!a.isMaterialOnly)
                    _detailRow('🎮', 'What to do', 'Play ${a.activityLabel}'),
                  if (a.requiresSubmission)
                    _detailRow('📤', 'Hand in', 'Upload your work when you finish'),
                  const SizedBox(height: 6),
                  if (a.isDone)
                    Center(
                      child: Text(
                        'Done ✓',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(const Color(0xFF10B981)),
                        ),
                      ),
                    )
                  else ...[
                    if (a.fileUrl != null || a.link != null) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (a.fileUrl != null)
                            _materialButton(
                                '📄 Open file',
                                ThemedColors.bg(const Color(0xFFE0E7FF)),
                                ThemedColors.bg(const Color(0xFF4338CA)),
                                    () => _openUrl(a.fileUrl!)),
                          if (a.link != null)
                            _materialButton(
                                '🔗 Open link',
                                ThemedColors.bg(const Color(0xFFDBEAFE)),
                                ThemedColors.bg(const Color(0xFF1D4ED8)),
                                    () => _openUrl(a.link!)),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Game to play.
                    if (!a.isMaterialOnly)
                      SizedBox(
                        width: double.infinity,
                        child: _startButton(
                          label: 'START ASSIGNMENT',
                          colors: [
                            ThemedColors.bg(const Color(0xFF6366F1)),
                            ThemedColors.bg(const Color(0xFF4F46E5)),
                          ],
                          onTap: () {
                            Navigator.pop(ctx);
                            _startChallenge(c);
                          },
                        ),
                      ),

                    // Hand-in: choose a file, then submit (with confirmation).
                    if (a.requiresSubmission) ...[
                      if (!a.isMaterialOnly) const SizedBox(height: 12),
                      GestureDetector(
                        onTap: sending
                            ? null
                            : () async {
                          final result = await FilePicker.platform
                              .pickFiles(withData: true);
                          final f = result?.files.firstOrNull;
                          if (f == null || !ctx.mounted) return;
                          setSheet(() {
                            picked = f;
                            uploadError = null;
                          });
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFEEF0FF)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: ThemedColors.line(const Color(0xFF6366F1)),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            picked == null
                                ? '📎 Choose a file'
                                : '📎 ${picked!.name}  (tap to change)',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF4338CA)),
                            ),
                          ),
                        ),
                      ),
                      if (picked == null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Pick your file first, then tap Submit.',
                          style: TextStyle(
                              fontSize: 13,
                              color: ThemedColors.fg(const Color(0xFF6B7280))),
                        ),
                      ],
                      if (uploadError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          uploadError!,
                          style: TextStyle(
                              fontSize: 13,
                              color: ThemedColors.fg(const Color(0xFFDC2626))),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Opacity(
                        opacity: (picked == null || sending) ? 0.5 : 1,
                        child: SizedBox(
                          width: double.infinity,
                          child: _startButton(
                            label: sending ? 'SENDING…' : '📤 SUBMIT WORK',
                            colors: [
                              ThemedColors.bg(const Color(0xFF6366F1)),
                              ThemedColors.bg(const Color(0xFF4F46E5)),
                            ],
                            onTap: () async {
                              final f = picked;
                              if (f == null || sending) return;
                              final bytes = f.bytes;
                              if (bytes == null) {
                                setSheet(() => uploadError =
                                "Couldn't read that file. Please choose it again.");
                                return;
                              }
                              final sure = await showDialog<bool>(
                                context: ctx,
                                builder: (d) => AlertDialog(
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20)),
                                  title: const Text('Are you sure?'),
                                  content: Text(
                                      'Send "${f.name}" to your teacher?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(d, false),
                                      child: const Text('No'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(d, true),
                                      child: const Text('Yes'),
                                    ),
                                  ],
                                ),
                              );
                              if (sure != true || !ctx.mounted) return;
                              setSheet(() {
                                sending = true;
                                uploadError = null;
                              });
                              try {
                                await TeacherAssignmentService.submit(
                                    a.id, _childId, f.name, bytes);
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content:
                                      Text('Sent to your teacher! 🎉')),
                                );
                                _refreshDashboard();
                              } catch (e) {
                                if (!ctx.mounted) return;
                                setSheet(() {
                                  sending = false;
                                  uploadError =
                                  "Couldn't send that. Try again. (${e.toString().replaceFirst('Exception: ', '')})";
                                });
                              }
                            },
                          ),
                        ),
                      ),
                    ]

                    // File/link only, nothing to hand in.
                    else if (a.isMaterialOnly)
                      SizedBox(
                        width: double.infinity,
                        child: _startButton(
                          label: '✓ MARK AS COMPLETED',
                          colors: [
                            ThemedColors.bg(const Color(0xFF10B981)),
                            ThemedColors.bg(const Color(0xFF059669)),
                          ],
                          onTap: () {
                            Navigator.pop(ctx);
                            _markDone(a);
                          },
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Future<void> _startChallenge(_Challenge c) async {
    final a = c.assignment;
    // Hand-in assignments go through the details sheet (choose file, then
    // confirm), never straight to the picker.
    if (a != null && a.isMaterialOnly && a.requiresSubmission) {
      await _showAssignmentDetails(c);
      return;
    }
    if (a != null && a.isMaterialOnly) {
      final url = a.fileUrl ?? a.link;
      if (url != null) await _openUrl(url);
      return;
    }
    final route = AppRoutes.routeForActivity(c.activityCode);
    if (route == null) {
      _handleTabChange('learn');
      return;
    }
    await Navigator.pushNamed(context, route, arguments: {'childId': _childId});
    // The finished session updates done/not done and the recommendation.
    if (mounted) _refreshDashboard();
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url.contains('://') ? url : 'https://$url');
    final ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open that. Ask a grown-up for help.")),
      );
    }
  }

  /// The child picks any file and hands it in to the teacher.
  Future<void> _submitWork(TeacherAssignment a) async {
    if (_submittingId != null) return;
    final result = await FilePicker.platform.pickFiles(withData: true);
    final picked = result?.files.firstOrNull;
    final bytes = picked?.bytes;
    if (picked == null || bytes == null) return;
    setState(() => _submittingId = a.id);
    try {
      await TeacherAssignmentService.submit(a.id, _childId, picked.name, bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sent to your teacher! 🎉')),
      );
      _refreshDashboard();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Couldn't send that. Try again. (${e.toString().replaceFirst('Exception: ', '')})")),
      );
    } finally {
      if (mounted) setState(() => _submittingId = null);
    }
  }

  Future<void> _markDone(TeacherAssignment a) async {
    try {
      await TeacherAssignmentService.markDone(a.id, _childId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Great job! Marked as completed 🎉')),
      );
      _refreshDashboard();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Couldn't save that. Try again. ($e)")),
      );
    }
  }

  /// Child-facing wording for each of the three states. None of them invent
  /// a score, and none of them imply the child is behind.
  String _suggestionHeadline(Recommendation? rec) {
    if (rec == null) return 'Pick a game and let\'s get started!';
    switch (rec.status) {
      case RecommendationStatus.ok:
        final skill = rec.skillDisplay;
        return skill == null
            ? 'Here is a good one to try next.'
            : "Let's practise ${_childFriendly(skill)}.";
      case RecommendationStatus.allMastered:
        return "You're on top of everything right now. Pick any game you like!";
      case RecommendationStatus.insufficientData:
        return 'Play a few more rounds and I\'ll have a tip for you!';
    }
  }

  /// The registry's wording is already plain English; this only trims the
  /// trailing examples, which read as clutter on a child's screen.
  String _childFriendly(String display) {
    final cut = display.indexOf(' like ');
    return cut == -1 ? display : display.substring(0, cut);
  }

  static const int _challengeCount = 3;

  /// Today's games, in priority order:
  ///   1. every teacher assignment not done yet (oldest first);
  ///   2. the Recommendation Engine's pick for a weak skill;
  ///   3. the next stops on the learning path (most important skills).
  /// Each game appears once. A recommended game counts as done once it has
  /// been finished today.
  List<_Challenge> _todaysChallenges() {
    final out = <_Challenge>[];
    final seen = <String>{};
    // Challenge and Assignments are separate tabs, so each has its own list:
    // every pending assignment, and up to [_challengeCount] recommended
    // games. A teacher-set game no longer hides the same recommended game.
    var challengeRows = 0;
    void add(_Challenge c) {
      final a = c.assignment;
      // Each file/link/hand-in task is its own row; games appear once per tab.
      final key = a != null && (a.isMaterialOnly || a.requiresSubmission)
          ? 'assignment:${a.id}'
          : '${c.isAssignment ? 'a' : 'c'}:${c.activityCode}';
      if (!c.isAssignment && challengeRows >= _challengeCount) return;
      if (seen.add(key)) {
        out.add(c);
        if (!c.isAssignment) challengeRows++;
      }
    }

    for (final a in _teacherAssignments) {
      add(_Challenge(
        activityCode: a.activityCode,
        label: a.isMaterialOnly ? a.displayTitle : a.activityLabel,
        subtitle: a.note == null
            ? 'From your teacher'
            : 'From your teacher: “${a.note}”',
        isAssignment: true,
        assignment: a,
      ));
    }
    final rec = _recommendation;
    if (rec != null) {
      if (rec.hasSuggestion) {
        final skill = rec.skillDisplay;
        add(_Challenge(
          activityCode: rec.activityCode!,
          label: rec.activityLabel,
          subtitle: skill == null
              ? 'Picked for you'
              : 'Practise ${_childFriendly(skill)}',
          isDone: _playedToday.contains(rec.activityCode),
        ));
      }
      for (final stop in rec.learningPath) {
        final skill = stop.skillDisplay;
        add(_Challenge(
          activityCode: stop.activityCode,
          label: '${stop.activityName}, Level ${stop.levelNumber}',
          subtitle: skill == null
              ? 'Picked for you'
              : 'Practise ${_childFriendly(skill)}',
          isDone: _playedToday.contains(stop.activityCode),
        ));
      }
    }
    return out;
  }

  Widget _buildLearningPathSection() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Your Learning Path',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))),
              ),
            ),
            GestureDetector(
              onTap: () => _handleTabChange('map'),
              child: Row(
                children: [
                  Text('See All', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6366F1)), fontWeight: FontWeight.w500)),
                  Icon(Icons.chevron_right, size: 16, color: ThemedColors.fg(const Color(0xFF6366F1))),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LearningPathPreview(
          // Real unlocked levels for this child, with the suggested
          // activity starred. The star is a highlight only — what is
          // unlocked comes from activity_progress, which only Adaptive
          // Difficulty writes.
          childId: _childId,
          recommendedActivityCode: _recommendation?.activityCode,
          // Weak skills first, otherwise the most important ones — built by
          // the engine and stored with the recommendation.
          path: _recommendation?.learningPath ?? const [],
          onStationClick: (stationId, status) async {
            // Tapping a stop starts that game. A code with no screen (the
            // demo path) falls back to the map, as before.
            final route = AppRoutes.routeForActivity(stationId);
            if (route == null) {
              if (status != 'locked') _handleTabChange('map');
              return;
            }
            await Navigator.pushNamed(
              context,
              route,
              arguments: {'childId': _childId},
            );
            // The finished session recomputed the path; show the new one.
            if (mounted) _refreshDashboard();
          },
        ),
      ],
    );
  }

  Widget _buildExploreCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFEFEFE)),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2)),
        ],
        border: Border(left: BorderSide(color: ThemedColors.line(const Color(0xFFBB6BD9)), width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '🎮 Explore All Activities',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))),
                ),
              ),
              GestureDetector(
                onTap: () => _handleTabChange('learn'),
                child: Row(
                  children: [
                    Text('Browse', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFFBB6BD9)), fontWeight: FontWeight.w500)),
                    Icon(Icons.chevron_right, size: 16, color: ThemedColors.fg(const Color(0xFFBB6BD9))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Want to try something different? Browse all games and exercises!',
            style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.8),
          ),
          const SizedBox(height: 16),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ..._categories.map((cat) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _selectedCategory = cat['name']);
                      _handleTabChange('learn');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: cat['color'] as Color,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Text(cat['emoji'], style: const TextStyle(fontSize: 16)),
                          const SizedBox(width: 4),
                          Text(cat['name'], style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333)))),
                        ],
                      ),
                    ),
                  ),
                )),
                GestureDetector(
                  onTap: () { setState(() => _selectedCategory = 'All'); _handleTabChange('learn'); },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF3F4F6)), borderRadius: BorderRadius.circular(20)),
                    child: Row(children: [
                      Text('More', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      const SizedBox(width: 4),
                      Icon(Icons.arrow_forward, size: 16, color: ThemedColors.fg(const Color(0xFF6B7280))),
                    ]),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          GestureDetector(
            onTap: () => _handleTabChange('learn'),
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [ThemedColors.bg(const Color(0xFFBB6BD9)), ThemedColors.bg(const Color(0xFF9B59B6))]),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text('EXPLORE ALL ACTIVITIES', style: TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickPlaySection() {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            constraints: const BoxConstraints(minHeight: 150),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [ThemedColors.bg(const Color(0xFFE8F4FD)), ThemedColors.bg(const Color(0xFFD6E9F8))],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                Text('💬 Need Help?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                const SizedBox(height: 8),
                const Text('🤖', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => context.read<CompanionController>().openChat(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFF6366F1)), borderRadius: BorderRadius.circular(8)),
                    child: Text('ASK YOUR AI BUDDY', style: TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),

        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            constraints: const BoxConstraints(minHeight: 150),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [ThemedColors.bg(const Color(0xFFFFF9E6)), ThemedColors.bg(const Color(0xFFFFF0CC))],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                Text("🎁 Today's Surprise!", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                const SizedBox(height: 4),
                Text(
                  _unclaimedAchievement == null
                      ? 'Keep learning to unlock your next badge! ✨'
                      : 'You earned ${_unclaimedAchievement!.definition.name}! ${_unclaimedAchievement!.definition.emoji}',
                  style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.6),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _unclaimedAchievement == null
                      ? () => _handleTabChange('rewards')
                      : () async {
                    final achievement = _unclaimedAchievement;
                    if (achievement != null) {
                      await _claimAchievement(achievement);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF2994A)), borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      _unclaimedAchievement == null ? 'VIEW REWARDS' : 'COLLECT NOW!',
                      style: TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── Real Tab Widgets ─────────────────────────────────────────────────────

  Future<void> _launchActivity(Activity activity) async {
    if (activity.id == 16 || activity.title == 'Pattern Detective') {
      await Navigator.pushNamed(context, AppRoutes.patternDetective,
          arguments: {'childId': _childId});
    } else if (activity.id == 17 || activity.title == 'Word Vines') {
      await Navigator.pushNamed(context, AppRoutes.wordVines,
          arguments: {'childId': _childId});
    } else if (activity.id == 21 || activity.title == 'Fill the Blank') {
      await Navigator.pushNamed(context, AppRoutes.fillTheBlank,
          arguments: {'childId': _childId});
    } else if (activity.id == 7 || activity.title == 'Rhyme Match') {
      await Navigator.pushNamed(context, AppRoutes.rhymeMatch,
          arguments: {'childId': _childId});
    } else if (activity.id == 8 || activity.title == 'Odd One Out') {
      await Navigator.pushNamed(context, AppRoutes.oddOneOut,
          arguments: {'childId': _childId});
    } else if (activity.id == 100 || activity.title == 'Monster Names') {
      await Navigator.pushNamed(context, AppRoutes.monsterNames,
          arguments: {'childId': _childId});
    } else if (activity.id == 101 || activity.title == 'Beat Your Score') {
      await Navigator.pushNamed(context, AppRoutes.beatYourScore,
          arguments: {'childId': _childId});
    } else if (activity.id == 102 || activity.title == 'Word Machine') {
      await Navigator.pushNamed(context, AppRoutes.wordMachine,
          arguments: {'childId': _childId});
    } else if (activity.id == 103 || activity.title == 'Sound to Spell') {
      await Navigator.pushNamed(context, AppRoutes.soundToSpell,
          arguments: {'childId': _childId});
    } else if (activity.id == 104 || activity.title == 'Star Catcher') {
      await Navigator.pushNamed(context, AppRoutes.starCatcher,
          arguments: {'childId': _childId});
    } else if (activity.id == 22 || activity.title == 'Sound Smash') {
      await Navigator.pushNamed(context, AppRoutes.soundSmash,
          arguments: {'childId': _childId});
    } else if (activity.id == 24 || activity.title == 'Sound Detective') {
      await Navigator.pushNamed(context, AppRoutes.soundDetective,
          arguments: {'childId': _childId});
    } else if (activity.id == 1 || activity.title == 'Letter Trace') {
      await Navigator.pushNamed(context, AppRoutes.letterTrace,
          arguments: {'childId': _childId});
    } else if (activity.id == 23 || activity.title == 'Reading Time') {
      await Navigator.pushNamed(context, AppRoutes.readingTime,
          arguments: {'childId': _childId});
    } else {
      await Navigator.pushNamed(
        context,
        AppRoutes.activityPlayer,
        arguments: {'activity': activity, 'childId': _childId},
      );
    }

    if (mounted) await _refreshDashboard();
  }

  Widget _buildMapTab() {
    return MapTabView(
      childId: _childId,
      path: _recommendation?.learningPath ?? const [],
      recommendedActivityCode: _recommendation?.activityCode,
      onSelectActivity: _launchActivity,
      onOpenAI: () => context.read<CompanionController>().openChat(),
    );
  }

  Widget _buildLearnTab() {
    return LearnTabView(
      onSelectActivity: _launchActivity,
      onOpenAI: () => context.read<CompanionController>().openChat(),
      initialCategory: _selectedCategory,
    );
  }

  Widget _buildRewardsTab() {
    return RewardsTabView(
      totalPoints: _points,
      earnedAchievements: _achievements,
      achievementProgress: _achievementProgress,
      onClaim: _claimAchievement,
    );
  }

  Widget _buildProfileTab() {
    return ProfileTabView(
      level: _level,
      points: _points,
      streak: _streak,
      levelProgress: _levelProgress,
      pointsToNextLevel: _pointsToNextLevel,
      activitiesThisWeek: _activitiesThisWeek,
      learningMinutesThisWeek: _learningMinutesThisWeek,
      onLevelTap: _showLevelInfo,
      onPointsTap: _showShardInfo,
      onStreakTap: _showStreakInfo,
      recentAchievements: _achievements,
      onViewAllBadges: () => _handleTabChange('rewards'),
    );
  }

  // ─── Bottom Nav ───────────────────────────────────────────────────────────

  Widget _buildBottomNav() {
    final tabs = [
      {'view': 'home', 'icon': Icons.home, 'label': 'Home'},
      {'view': 'map', 'icon': Icons.map, 'label': 'Map'},
      {'view': 'learn', 'icon': Icons.menu_book, 'label': 'Learn', 'badge': true},
      {'view': 'rewards', 'icon': Icons.emoji_events, 'label': 'Rewards'},
      {'view': 'profile', 'icon': Icons.person, 'label': 'Profile', 'badge': true},
    ];

    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFEFEFE)),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x14000000)), blurRadius: 10, offset: const Offset(0, -2))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: tabs.map((tab) {
          final isActive = _currentView == tab['view'];
          final hasBadge = tab['badge'] == true;
          final activeColor = tab['view'] == 'home' ? ThemedColors.bg(const Color(0xFF8B5CF6)) : ThemedColors.bg(const Color(0xFF6366F1));

          // Shrinks below 72px on narrow phones so all five tabs fit.
          return Expanded(
            child: GestureDetector(
            onTap: () => _handleTabChange(tab['view'] as String),
            child: Center(
            child: SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (isActive)
                    Container(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [activeColor.withOpacity(0.15), Colors.transparent],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        tab['icon'] as IconData,
                        size: 28,
                        color: isActive ? activeColor : ThemedColors.fg(const Color(0xFF9CA3AF)),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tab['label'] as String,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                            color: isActive ? activeColor : ThemedColors.fg(const Color(0xFF9CA3AF)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (hasBadge)
                    Positioned(
                      top: 10,
                      right: 14,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFE53E3E)),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPinSheetOverlay() {
    return Stack(
      children: [
        GestureDetector(
          onTap: () => setState(() { _showPinSheet = false; _pin = ''; _pinError = ''; }),
          child: Container(color: ThemedColors.bg(Colors.black).withOpacity(0.6)),
        ),

        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEEF2FF)), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Icon(Icons.lock, color: ThemedColors.fg(const Color(0xFF8B5CF6)), size: 32),
                ),
                const SizedBox(height: 16),
                Text('Enter Parent PIN', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                const SizedBox(height: 6),
                Text('Please enter your 4-digit PIN', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                const SizedBox(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (i) => Container(
                    width: 16, height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: _pin.length > i ? ThemedColors.bg(const Color(0xFF8B5CF6)) : ThemedColors.bg(const Color(0xFFD1D5DB)),
                      shape: BoxShape.circle,
                    ),
                  )),
                ),
                const SizedBox(height: 12),

                if (_pinError.isNotEmpty)
                  Text(_pinError, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFFEF4444)), fontWeight: FontWeight.w500)),
                const SizedBox(height: 12),

                SizedBox(
                  width: 240,
                  child: Column(
                    children: [
                      for (var row in [[1,2,3],[4,5,6],[7,8,9]])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: row.map((digit) => Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: _buildPinButton(digit.toString(), () => _handlePinInput(digit.toString())),
                            )).toList(),
                          ),
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: _buildPinButton('Clear', _handlePinClear, small: true)),
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: _buildPinButton('0', () => _handlePinInput('0'))),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: GestureDetector(
                              onTap: _handlePinDelete,
                              child: Container(
                                width: 64, height: 56,
                                decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF3F4F6)), borderRadius: BorderRadius.circular(16)),
                                alignment: Alignment.center,
                                child: Icon(Icons.backspace_outlined, color: ThemedColors.fg(const Color(0xFF6B7280))),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                GestureDetector(
                  onTap: () => setState(() { _showPinSheet = false; _pin = ''; _pinError = ''; }),
                  child: Container(
                    width: double.infinity, height: 48,
                    decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF3F4F6)), borderRadius: BorderRadius.circular(12)),
                    alignment: Alignment.center,
                    child: Text('Cancel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPinButton(String label, VoidCallback onTap, {bool small = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64, height: 56,
        decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF3F4F6)), borderRadius: BorderRadius.circular(16)),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: small ? 14 : 22,
            fontWeight: FontWeight.w600,
            color: small ? ThemedColors.fg(const Color(0xFF6B7280)) : ThemedColors.fg(const Color(0xFF333333)),
          ),
        ),
      ),
    );
  }
}

/// One game in the Today's Challenge list, whichever source it came from.
class _Challenge {
  final String activityCode;
  final String label;
  final String subtitle;
  final bool isDone;

  /// Set by a teacher, as opposed to picked by the Recommendation Engine.
  final bool isAssignment;

  /// The teacher's assignment behind this row, if any.
  final TeacherAssignment? assignment;

  const _Challenge({
    required this.activityCode,
    required this.label,
    required this.subtitle,
    this.isDone = false,
    this.isAssignment = false,
    this.assignment,
  });
}