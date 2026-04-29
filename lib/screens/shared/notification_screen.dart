import 'package:flutter/material.dart';

// ─────────────────────────────────────────
// Data model
// ─────────────────────────────────────────
enum _NotifType { assignment, deadline, alert, completion }

class _Notif {
  final int id;
  final _NotifType type;
  final String title;
  final String subtext;
  final String timestamp;
  bool isRead;

  _Notif({
    required this.id,
    required this.type,
    required this.title,
    required this.subtext,
    required this.timestamp,
    required this.isRead,
  });
}

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  late List<_Notif> _notifications;

  @override
  void initState() {
    super.initState();
    _notifications = [
      _Notif(
        id: 1,
        type: _NotifType.assignment,
        title: 'New assignment added: Letter Recognition Practice',
        subtext: 'Assigned by teacher',
        timestamp: '2h ago',
        isRead: false,
      ),
      _Notif(
        id: 2,
        type: _NotifType.deadline,
        title: 'Deadline approaching: Phonics Sound Blending',
        subtext: 'Due in 1 day',
        timestamp: '3h ago',
        isRead: false,
      ),
      _Notif(
        id: 3,
        type: _NotifType.alert,
        title: 'Progress below average in Reading Fluency',
        subtext: 'Needs attention',
        timestamp: '5h ago',
        isRead: false,
      ),
      _Notif(
        id: 4,
        type: _NotifType.completion,
        title: 'Assignment completed: Spelling Practice - Week 3',
        subtext: 'AI Score: 8/10',
        timestamp: '1d ago',
        isRead: true,
      ),
      _Notif(
        id: 5,
        type: _NotifType.assignment,
        title: 'New assignment added: Reading Comprehension',
        subtext: 'Assigned by teacher',
        timestamp: '1d ago',
        isRead: true,
      ),
      _Notif(
        id: 6,
        type: _NotifType.completion,
        title: 'Assignment completed: Word Recognition Speed',
        subtext: 'AI Score: 9/10',
        timestamp: '2d ago',
        isRead: true,
      ),
    ];
  }

  int get _unreadCount => _notifications.where((n) => !n.isRead).length;

  void _markAllRead() =>
      setState(() {
        for (final n in _notifications) {
          n.isRead = true;
        }
      });

  void _markRead(int id) =>
      setState(() {
        final idx = _notifications.indexWhere((n) => n.id == id);
        if (idx != -1) _notifications[idx].isRead = true;
      });

  // ── style helpers ──
  Color _iconColor(_NotifType t) {
    switch (t) {
      case _NotifType.assignment: return const Color(0xFF5B9BD5);
      case _NotifType.deadline:   return const Color(0xFFF59E0B);
      case _NotifType.alert:      return const Color(0xFFEF4444);
      case _NotifType.completion: return const Color(0xFF48BB78);
    }
  }

  Color _iconBg(_NotifType t) {
    switch (t) {
      case _NotifType.assignment: return const Color(0xFFEFF6FF);
      case _NotifType.deadline:   return const Color(0xFFFEF3E8);
      case _NotifType.alert:      return const Color(0xFFFEF2F2);
      case _NotifType.completion: return const Color(0xFFE6F9F0);
    }
  }

  IconData _iconData(_NotifType t) {
    switch (t) {
      case _NotifType.assignment: return Icons.menu_book_outlined;
      case _NotifType.deadline:   return Icons.access_time;
      case _NotifType.alert:      return Icons.error_outline;
      case _NotifType.completion: return Icons.check_circle_outline;
    }
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F1E8),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              _notifications.isEmpty
                  ? _buildEmptyState()
                  : _buildList(),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back,
              color: Color(0xFF2D3748), size: 22),
          label: const Text('Back to Dashboard',
              style: TextStyle(
                  color: Color(0xFF2D3748),
                  fontSize: 17,
                  fontWeight: FontWeight.w500)),
          style: TextButton.styleFrom(
              padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: const Text('Notifications 🔔',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF2D3748))),
            ),
            if (_unreadCount > 0)
              TextButton.icon(
                onPressed: _markAllRead,
                icon: const Icon(Icons.done_all,
                    size: 16, color: Color(0xFF5B9BD5)),
                label: const Text('Mark all as read',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF5B9BD5))),
                style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          _unreadCount > 0
              ? '$_unreadCount new notification${_unreadCount > 1 ? 's' : ''}'
              : 'All caught up!',
          style:
          const TextStyle(fontSize: 14, color: Color(0xFF718096)),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // EMPTY STATE
  // ─────────────────────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 64),
        child: Column(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: Color(0xFFE6F9F0),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.notifications_none,
                  color: Color(0xFF48BB78), size: 40),
            ),
            const SizedBox(height: 16),
            const Text('No new notifications 🎉',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2D3748))),
            const SizedBox(height: 8),
            const Text(
                "You're all caught up! Check back later for updates.",
                style: TextStyle(
                    fontSize: 14, color: Color(0xFF718096))),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // LIST
  // ─────────────────────────────────────────
  Widget _buildList() {
    return Column(
      children: _notifications
          .map((n) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _notifCard(n),
      ))
          .toList(),
    );
  }

  Widget _notifCard(_Notif n) {
    return GestureDetector(
      onTap: () => _markRead(n.id),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon circle
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _iconBg(n.type),
                shape: BoxShape.circle,
              ),
              child: Icon(_iconData(n.type),
                  color: _iconColor(n.type), size: 20),
            ),
            const SizedBox(width: 14),
            // Text content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.title,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: n.isRead
                              ? FontWeight.w500
                              : FontWeight.w600,
                          color: n.isRead
                              ? const Color(0xFF4A5568)
                              : const Color(0xFF333333),
                          height: 1.4)),
                  const SizedBox(height: 4),
                  Text(n.subtext,
                      style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF6B7280),
                          height: 1.5)),
                  const SizedBox(height: 4),
                  Text(n.timestamp,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF9CA3AF))),
                ],
              ),
            ),
            // Unread dot
            if (!n.isRead)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 4),
                decoration: const BoxDecoration(
                    color: Color(0xFFEF4444), shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}