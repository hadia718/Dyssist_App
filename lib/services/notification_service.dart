// lib/services/notification_service.dart
//
// Central notification service.
// When a child completes any assessment, this service:
//   1. Looks up the child's parent and name
//   2. Inserts a notification row for the parent
//   3. Inserts a notification row for EVERY teacher in the system
//
// Each step has its own try-catch so a failure in one never blocks the others.

import 'package:flutter/foundation.dart';
import 'auth_service.dart';
import 'supabase_client.dart';

// ─── Model ────────────────────────────────────────────────────────────────────

class AppNotification {
  final String id;
  final String recipientId;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> metadata;
  bool isRead;
  final DateTime createdAt;

  AppNotification({
    required this.id,
    required this.recipientId,
    required this.type,
    required this.title,
    required this.body,
    required this.metadata,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromMap(Map<String, dynamic> m) {
    return AppNotification(
      id:          m['id'] as String,
      recipientId: m['recipient_id'] as String,
      type:        m['type'] as String? ?? 'assessment_complete',
      title:       m['title'] as String? ?? '',
      body:        m['body'] as String? ?? '',
      metadata:    (m['metadata'] as Map<String, dynamic>?) ?? {},
      isRead:      m['is_read'] as bool? ?? false,
      createdAt:   DateTime.parse(m['created_at'] as String),
    );
  }

  /// Human-readable relative time (e.g. "2h ago", "3d ago")
  String get relativeTime {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours  < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays   < 1) return '${diff.inHours}h ago';
    if (diff.inDays   < 7) return '${diff.inDays}d ago';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }
}

// ─── Service ──────────────────────────────────────────────────────────────────

class NotificationService {
  static const _table = 'notifications';

  // ── Send assessment-complete notification ────────────────────────────────

  /// Called whenever a child finishes an assessment.
  /// Notifies the child's parent AND all teachers (each in its own try-catch).
  static Future<void> sendAssessmentNotification({
    String? childId,
    required String assessmentType,
    required int score,
    String? riskLevel,
  }) async {
    // ── Step 1: resolve child name + parent_id ─────────────────────────────
    Map<String, dynamic>? child;
    try {
      if (childId != null && childId.isNotEmpty) {
        child = await supabase
            .from('children')
            .select('id, name, parent_id')
            .eq('id', childId)
            .maybeSingle();
      }
      // Fallback: look up child via the logged-in parent's account
      if (child == null) {
        final user = authService.currentUser;
        if (user != null) {
          child = await supabase
              .from('children')
              .select('id, name, parent_id')
              .eq('parent_id', user.id)
              .maybeSingle();
        }
      }
    } catch (e) {
      debugPrint('NotificationService: child lookup error — $e');
    }

    final childName = (child?['name'] as String?) ?? 'Your child';
    // Fallback: if parent_id is missing from child row, use the logged-in user
    final parentId  = (child?['parent_id'] as String?)
        ?? authService.currentUser?.id;

    // ── Step 2: build shared payload ───────────────────────────────────────
    final riskText = riskLevel != null ? ' · $riskLevel' : '';
    final title    = '$childName completed $assessmentType';
    final body     = 'Score: $score%$riskText';
    final meta     = <String, dynamic>{
      'assessment_type': assessmentType,
      'score':           score,
      'child_name':      childName,
      if (riskLevel != null) 'risk_level': riskLevel,
      if (childId   != null) 'child_id':   childId,
    };

    // ── Step 3: notify parent (independent try-catch) ─────────────────────
    if (parentId != null) {
      try {
        await supabase.from(_table).insert({
          'recipient_id': parentId,
          'type':         'assessment_complete',
          'title':        title,
          'body':         body,
          'metadata':     meta,
          'is_read':      false,
        });
        debugPrint('NotificationService: parent notification sent ✓');
      } catch (e) {
        debugPrint('NotificationService: parent insert failed — $e');
      }
    } else {
      debugPrint('NotificationService: parentId is null — no parent notif');
    }

    // ── Step 4: notify ONLY the teachers linked to this child ─────────────
    try {
      final resolvedChildId = (child?['id'] as String?) ?? childId;
      if (resolvedChildId == null || resolvedChildId.isEmpty) {
        debugPrint('NotificationService: child id unknown — no teacher notif');
        return;
      }

      final linkRows = await supabase
          .from('teacher_links')
          .select('teacher_id')
          .eq('child_id', resolvedChildId)
          .eq('status', 'accepted');

      final teacherIds = (linkRows as List)
          .map((r) => r['teacher_id'] as String?)
          .where((id) => id != null && id != parentId) // skip if parent is also the teacher
          .map((id) => id!)
          .toSet(); // no duplicates

      final inserts = teacherIds
          .map((tid) => {
                'recipient_id': tid,
                'type':         'assessment_complete',
                'title':        title,
                'body':         body,
                'metadata':     meta,
                'is_read':      false,
              })
          .toList();

      if (inserts.isNotEmpty) {
        await supabase.from(_table).insert(inserts);
        debugPrint('NotificationService: ${inserts.length} teacher notification(s) sent ✓');
      } else {
        debugPrint('NotificationService: child has no linked teachers');
      }
    } catch (e) {
      debugPrint('NotificationService: teacher notification failed — $e');
    }
  }

  // ── Fetch current user's notifications ───────────────────────────────────

  static Future<List<AppNotification>> fetchNotifications() async {
    final user = authService.currentUser;
    if (user == null) return [];

    try {
      final rows = await supabase
          .from(_table)
          .select()
          .eq('recipient_id', user.id)
          .order('created_at', ascending: false)
          .limit(50);

      return (rows as List)
          .map((r) => AppNotification.fromMap(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('NotificationService.fetchNotifications error: $e');
      return [];
    }
  }

  // ── Mark single notification as read ─────────────────────────────────────

  static Future<void> markAsRead(String notificationId) async {
    try {
      await supabase
          .from(_table)
          .update({'is_read': true})
          .eq('id', notificationId);
    } catch (e) {
      debugPrint('NotificationService.markAsRead error: $e');
    }
  }

  // ── Mark all notifications as read ───────────────────────────────────────

  static Future<void> markAllAsRead() async {
    final user = authService.currentUser;
    if (user == null) return;
    try {
      await supabase
          .from(_table)
          .update({'is_read': true})
          .eq('recipient_id', user.id)
          .eq('is_read', false);
    } catch (e) {
      debugPrint('NotificationService.markAllAsRead error: $e');
    }
  }

  // ── Unread count (for badge) ──────────────────────────────────────────────

  static Future<int> unreadCount() async {
    final user = authService.currentUser;
    if (user == null) return 0;
    try {
      final rows = await supabase
          .from(_table)
          .select('id')
          .eq('recipient_id', user.id)
          .eq('is_read', false);
      return (rows as List).length;
    } catch (_) {
      return 0;
    }
  }
}
