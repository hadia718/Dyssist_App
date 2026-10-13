import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../shared/notification_screen.dart';
import '../shared/profile_screen.dart';
import '../shared/settings_screen.dart';
import '../../services/child_service.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../teacher/assignment_details_screen.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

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
    with TickerProviderStateMixin {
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

  int _level = 5;
  int _points = 1250;
  int _streak = 5;

  late AnimationController _floatController1;
  late AnimationController _floatController2;
  late Animation<double> _floatAnim1;
  late Animation<double> _floatAnim2;

  final List<Map<String, dynamic>> _categories = [
    {'id': 1, 'name': 'Writing', 'emoji': '✏️', 'color': Color(0xFFD6E9F8)},
    {'id': 2, 'name': 'Letters', 'emoji': '🔤', 'color': Color(0xFFE8D6F8)},
    {'id': 3, 'name': 'Sounds', 'emoji': '🎵', 'color': Color(0xFFF8E6D6)},
    {'id': 4, 'name': 'Reading', 'emoji': '📚', 'color': Color(0xFFD6F8E8)},
    {'id': 5, 'name': 'Games', 'emoji': '🎨', 'color': Color(0xFFF8D6E8)},
  ];

  @override
  void initState() {
    super.initState();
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
  }

  // Human-readable blurb per tab so the companion can answer
  // "what is this" / "where am I" without guessing.
  static const Map<String, String> _tabDescriptions = {
    'home':    'Child is on the dashboard home tab — the main landing screen '
        'with quick links to activities, streak/points, and recent progress.',
    'map':     'Child is viewing the learning map tab — a visual path of '
        'stations/levels showing what\'s completed, current, and locked.',
    'learn':   'Child is on the learn tab — browsing learning activities and '
        'games grouped by category (Writing, Letters, Sounds, Reading, Games).',
    'rewards': 'Child is on the rewards tab — viewing points, badges, and '
        'streaks earned so far.',
    'profile': 'Child is on the profile tab — where they can see and edit '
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

  void _handleTabChange(String newView) {
    setState(() => _currentView = newView);
    _reportDashboardContext();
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

  @override
  void dispose() {
    _floatController1.dispose();
    _floatController2.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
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
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF3E8FF),
                  Color(0xFFE8F4FD),
                  Color(0xFFD6F8E8),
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
              userName: childService.currentChild?['name'] ?? 'Alex',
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
                child: Opacity(
                  opacity: 0.2,
                  child: const Text('⭐', style: TextStyle(fontSize: 36)),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _floatAnim2,
              builder: (context, child) => Positioned(
                top: 128 + _floatAnim2.value,
                right: 80,
                child: Opacity(
                  opacity: 0.2,
                  child: const Text('🌟', style: TextStyle(fontSize: 28)),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _floatAnim1,
              builder: (context, child) => Positioned(
                bottom: 160 + _floatAnim1.value,
                left: 80,
                child: Opacity(
                  opacity: 0.15,
                  child: const Text('📖', style: TextStyle(fontSize: 44)),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _floatAnim2,
              builder: (context, child) => Positioned(
                top: 256 + _floatAnim2.value,
                right: 40,
                child: Opacity(
                  opacity: 0.15,
                  child: const Text('🎨', style: TextStyle(fontSize: 36)),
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
        color: Colors.white.withOpacity(0.95),
        border: Border(
          bottom: BorderSide(color: Colors.grey.withOpacity(0.2)),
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
              child: const Icon(Icons.menu, color: Color(0xFF8B5CF6), size: 28),
            ),
          ),

          // Logo
          Expanded(
            child: Center(
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6), Color(0xFFEC4899)],
                ).createShader(bounds),
                child: const Text(
                  'Dyssist',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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
                  child: const Icon(Icons.volume_up, color: Color(0xFF8B5CF6), size: 24),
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
                    children: const [
                      Icon(Icons.lock, color: Color(0xFF6B7280), size: 20),
                      Text('Parents', style: TextStyle(fontSize: 8, color: Color(0xFF6B7280))),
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
                    color: const Color(0xFFD6F8E8),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF8B5CF6).withOpacity(0.3),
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
    return SingleChildScrollView(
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
    );
  }

  Widget _buildGreetingCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.85),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8B5CF6).withOpacity(0.2),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(color: Colors.white.withOpacity(0.8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Good morning, ${childService.currentChild?['name'] ?? 'Alex'}! 👋',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
                ),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
                    children: [
                      TextSpan(text: 'Level $_level • '),
                      TextSpan(
                        text: '⭐ ${_points.toString()} star-shards',
                        style: const TextStyle(
                          color: Color(0xFFFACC15),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Streak badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFFF5F0), Color(0xFFFFE5DC)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF97316), width: 2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFF97316).withOpacity(0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.local_fire_department, color: Color(0xFFF97316), size: 20),
                const SizedBox(width: 4),
                Text(
                  '$_streak',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF97316),
                  ),
                ),
                const SizedBox(width: 4),
                const Text('✨', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssignmentsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.85),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withOpacity(0.2),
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
              decoration: const BoxDecoration(
                color: Color(0xFF6366F1),
                borderRadius: BorderRadius.only(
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
                    const Text(
                      "Today's Assignments 📘",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                    const SizedBox(height: 16),

                    _buildAssignmentItem(
                      'Read 3 short stories',
                      '60%',
                      'AI Score: 8/10',
                      false,
                    ),
                    const SizedBox(height: 12),
                    _buildAssignmentItem(
                      'Answer fun questions',
                      '100%',
                      'AI Score: 9/10',
                      true,
                    ),
                    const SizedBox(height: 16),

                    // Progress text
                    const Text(
                      '60% • 2/3 completed',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF6B7280),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Progress bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: const LinearProgressIndicator(
                        value: 0.6,
                        minHeight: 12,
                        backgroundColor: Color(0xFFE5E7EB),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Color(0xFF6366F1),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Start button
                    GestureDetector(
                      onTap: () => _handleTabChange('assignments'),
                      child: Container(
                        width: double.infinity,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'START ASSIGNMENT',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssignmentItem(String title, String percent, String score, bool isComplete) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('•', style: TextStyle(color: Color(0xFF6366F1), fontSize: 16)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 16, color: Color(0xFF333333), fontWeight: FontWeight.w500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    percent,
                    style: TextStyle(
                      fontSize: 14,
                      color: isComplete ? const Color(0xFF10B981) : const Color(0xFF6366F1),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(score, style: const TextStyle(fontSize: 13, color: Color(0xFF9CA3AF))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLearningPathSection() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Your Learning Path',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFF333333)),
            ),
            GestureDetector(
              onTap: () => _handleTabChange('map'),
              child: Row(
                children: const [
                  Text('See All', style: TextStyle(fontSize: 14, color: Color(0xFF6366F1), fontWeight: FontWeight.w500)),
                  Icon(Icons.chevron_right, size: 16, color: Color(0xFF6366F1)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LearningPathPreview(
          onStationClick: (stationId, status) {
            if (status != 'locked') _handleTabChange('map');
          },
        ),
      ],
    );
  }

  Widget _buildExploreCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFEFEFE),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2)),
        ],
        border: const Border(left: BorderSide(color: Color(0xFFBB6BD9), width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '🎮 Explore All Activities',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFF333333)),
              ),
              GestureDetector(
                onTap: () => _handleTabChange('learn'),
                child: Row(
                  children: const [
                    Text('Browse', style: TextStyle(fontSize: 14, color: Color(0xFFBB6BD9), fontWeight: FontWeight.w500)),
                    Icon(Icons.chevron_right, size: 16, color: Color(0xFFBB6BD9)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Want to try something different? Browse all games and exercises!',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B7280), height: 1.8),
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
                          Text(cat['name'], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF333333))),
                        ],
                      ),
                    ),
                  ),
                )),
                GestureDetector(
                  onTap: () { setState(() => _selectedCategory = 'All'); _handleTabChange('learn'); },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(20)),
                    child: const Row(children: [
                      Text('More', style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward, size: 16, color: Color(0xFF6B7280)),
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
                gradient: const LinearGradient(colors: [Color(0xFFBB6BD9), Color(0xFF9B59B6)]),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: const Text('EXPLORE ALL ACTIVITIES', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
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
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFE8F4FD), Color(0xFFD6E9F8)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                const Text('💬 Need Help?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                const SizedBox(height: 8),
                const Text('🤖', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => context.read<CompanionController>().openChat(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(8)),
                    child: const Text('ASK YOUR AI BUDDY', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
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
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFF9E6), Color(0xFFFFF0CC)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                const Text("🎁 Today's Surprise!", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                const SizedBox(height: 4),
                const Text('You earned a DRAGON STICKER! 🐲', style: TextStyle(fontSize: 12, color: Color(0xFF6B7280), height: 1.6), textAlign: TextAlign.center),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => _handleTabChange('rewards'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xFFF2994A), borderRadius: BorderRadius.circular(8)),
                    child: const Text('COLLECT NOW!', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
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

  Widget _buildMapTab() {
    return MapTabView(
      onOpenAI: () => context.read<CompanionController>().openChat(),
    );
  }

  Widget _buildLearnTab() {
    return LearnTabView(
      onSelectActivity: (activity) {
        if (activity.id == 16 || activity.title == 'Pattern Detective') {
          Navigator.pushNamed(context, AppRoutes.patternDetective);
        } else if (activity.id == 17 || activity.title == 'Word Vines') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.wordVines,
            arguments: {'childId': childId},
          );
        } else if (activity.title == 'Fill the Blank') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.fillTheBlank,
            arguments: {'childId': childId},
          );
        } else if (activity.id == 7 || activity.title == 'Rhyme Match') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.rhymeMatch,
            arguments: {'childId': childId},
          );
        } else if (activity.id == 8 || activity.title == 'Odd One Out') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.oddOneOut,
            arguments: {'childId': childId},
          );
        } else if (activity.id == 100) {
          Navigator.pushNamed(context, AppRoutes.monsterNames);
        } else if (activity.id == 101) {
          Navigator.pushNamed(context, AppRoutes.beatYourScore);
        } else if (activity.id == 102) {
          Navigator.pushNamed(context, AppRoutes.wordMachine);
        } else if (activity.id == 103) {
          Navigator.pushNamed(context, AppRoutes.soundToSpell);
        } else if (activity.id == 104) {
          Navigator.pushNamed(context, AppRoutes.starCatcher);
        } else if (activity.id == 22 || activity.title == 'Sound Smash') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.soundSmash,
            arguments: {'childId': childId},
          );
        } else if (activity.id == 24 || activity.title == 'Sound Detective') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.soundDetective,
            arguments: {'childId': childId},
          );
        } else if (activity.id == 1 || activity.title == 'Letter Trace') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.letterTrace,
            arguments: {'childId': childId},
          );
        } else if (activity.id == 23 || activity.title == 'Reading Time') {
          final childId = childService.currentChild?['id']?.toString() ?? '';
          Navigator.pushNamed(
            context,
            AppRoutes.readingTime,
            arguments: {'childId': childId},
          );
        } else {
          Navigator.pushNamed(
            context,
            AppRoutes.activityPlayer,
            arguments: {'activity': activity},
          );
        }
      },
      onOpenAI: () => context.read<CompanionController>().openChat(),
      initialCategory: _selectedCategory,
    );
  }

  Widget _buildRewardsTab() {
    return const RewardsTabView();
  }

  Widget _buildProfileTab() {
    return ProfileTabView(
      level: _level,
      points: _points,
      streak: _streak,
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
      decoration: const BoxDecoration(
        color: Color(0xFFFEFEFE),
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: tabs.map((tab) {
          final isActive = _currentView == tab['view'];
          final hasBadge = tab['badge'] == true;
          final activeColor = tab['view'] == 'home' ? const Color(0xFF8B5CF6) : const Color(0xFF6366F1);

          return GestureDetector(
            onTap: () => _handleTabChange(tab['view'] as String),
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
                        color: isActive ? activeColor : const Color(0xFF9CA3AF),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tab['label'] as String,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                          color: isActive ? activeColor : const Color(0xFF9CA3AF),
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
                        decoration: const BoxDecoration(
                          color: Color(0xFFE53E3E),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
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
          child: Container(color: Colors.black.withOpacity(0.6)),
        ),

        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(color: Color(0xFFEEF2FF), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const Icon(Icons.lock, color: Color(0xFF8B5CF6), size: 32),
                ),
                const SizedBox(height: 16),
                const Text('Enter Parent PIN', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                const SizedBox(height: 6),
                const Text('Please enter your 4-digit PIN', style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
                const SizedBox(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (i) => Container(
                    width: 16, height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: _pin.length > i ? const Color(0xFF8B5CF6) : const Color(0xFFD1D5DB),
                      shape: BoxShape.circle,
                    ),
                  )),
                ),
                const SizedBox(height: 12),

                if (_pinError.isNotEmpty)
                  Text(_pinError, style: const TextStyle(fontSize: 14, color: Color(0xFFEF4444), fontWeight: FontWeight.w500)),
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
                                decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(16)),
                                alignment: Alignment.center,
                                child: const Icon(Icons.backspace_outlined, color: Color(0xFF6B7280)),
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
                    decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(12)),
                    alignment: Alignment.center,
                    child: const Text('Cancel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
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
        decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(16)),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: small ? 14 : 22,
            fontWeight: FontWeight.w600,
            color: small ? const Color(0xFF6B7280) : const Color(0xFF333333),
          ),
        ),
      ),
    );
  }
}