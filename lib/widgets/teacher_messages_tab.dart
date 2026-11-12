import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_router.dart';
import '../screens/shared/chat_room_screen.dart';
import '../services/messaging_service.dart';
import '../services/supabase_client.dart';
import '../theme/themed_colors.dart';

String _timeLabel(DateTime? t) {
  if (t == null) return '';
  final l = t.toLocal();
  final now = DateTime.now();
  if (l.year == now.year && l.month == now.month && l.day == now.day) {
    return DateFormat.jm().format(l);
  }
  return DateFormat.MMMd().format(l);
}

class TeacherMessagesTab extends StatefulWidget {
  final VoidCallback? onBack;
  final String? initialLinkId;

  /// When set, only conversations with these children are shown (a group).
  final Set<String>? childIds;
  final String? groupName;

  const TeacherMessagesTab({
    super.key,
    this.onBack,
    this.initialLinkId,
    this.childIds,
    this.groupName,
  });

  @override
  State<TeacherMessagesTab> createState() => _TeacherMessagesTabState();
}

class _TeacherMessagesTabState extends State<TeacherMessagesTab> {
  bool _loading = true;
  String? _error;
  List<ChatLink> _links = [];
  ChatLink? _open;
  String? _initialLinkId;
  final Set<String> _busy = {};
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _initialLinkId = widget.initialLinkId;
    _load();
    final uid = supabase.auth.currentUser?.id;
    if (uid != null) {
      _channel = supabase
          .channel('teacher-links-$uid')
          .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'teacher_links',
        callback: (_) => _load(silent: true),
      )
          .subscribe();
    }
  }

  @override
  void dispose() {
    final ch = _channel;
    if (ch != null) supabase.removeChannel(ch);
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final links = await MessagingService.myLinks();
      if (!mounted) return;
      setState(() {
        _links = links;
        _loading = false;
        _error = null;

        if (_initialLinkId != null) {
          final m =
          links.where((l) => l.linkId == _initialLinkId && l.isAccepted);
          if (m.isNotEmpty) _open = m.first;
          _initialLinkId = null;
        }
        // Keep an open chat in sync, close it if the link was ended.
        final open = _open;
        if (open != null) {
          final m = links.where((l) => l.linkId == open.linkId);
          _open = (m.isEmpty || !m.first.isAccepted) ? null : m.first;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _respond(ChatLink l, String action, String okMessage) async {
    if (_busy.contains(l.linkId)) return;
    setState(() => _busy.add(l.linkId));
    try {
      await MessagingService.respond(l.linkId, action);
      _snack(okMessage);
      await _load(silent: true);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy.remove(l.linkId));
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child:
              Text(yes, style: TextStyle(color: ThemedColors.fg(Color(0xFFEF4444))))),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _decline(ChatLink l) async {
    if (!await _confirm(
        'Decline request?',
        '${l.parentName} will be told you declined, and cannot ask again for 7 days.',
        'Decline')) {
      return;
    }
    await _respond(l, 'decline', 'Request declined');
  }

  Future<void> _remove(ChatLink l) async {
    if (!await _confirm(
        'Remove connection?',
        'You will no longer be connected to ${l.parentName} (${l.childName}) and neither of you can send new messages.',
        'Remove')) {
      return;
    }
    await _respond(l, 'remove', 'Connection removed');
  }



  void _closeChat() {
    setState(() => _open = null);
    _load(silent: true);
  }

  // ─── BUILD ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_open != null) {
            _closeChat();
          } else {
            widget.onBack?.call();
          }
        },
        child: Builder(builder: (context) {
          final open = _open;
          if (open != null) {
            return ChatRoomScreen(
              link: open,
              onBack: _closeChat,
            );
          }
          return _buildInbox();
        }),
      ),
    );
  }

  Widget _buildInbox() {
    return Column(
      children: [
        Container(
          color: ThemedColors.bg(Colors.white),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(
            children: [
              if (widget.onBack != null)
                GestureDetector(
                  onTap: widget.onBack,
                  child: Icon(Icons.arrow_back,
                      size: 24, color: ThemedColors.fg(Color(0xFF9CA3AF))),
                ),
              if (widget.onBack != null) const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('💬 Messages',
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: ThemedColors.fg(Color(0xFF333333)))),
                    SizedBox(height: 2),
                    Text(widget.groupName == null ? 'Parents of your students' : '${widget.groupName} • parents of this group',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: ThemedColors.fg(Color(0xFF6B7280)))),
                  ],
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: ThemedColors.line(Color(0xFFE5E7EB))),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? _buildError()
              : _buildList(),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 40, color: ThemedColors.fg(Color(0xFF9CA3AF))),
            const SizedBox(height: 12),
            Text(_error ?? 'Something went wrong',
                textAlign: TextAlign.center,
                style: TextStyle(color: ThemedColors.fg(Color(0xFF6B7280)))),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _buildList() {
    final scope = widget.childIds;
    // Pending requests aren't linked yet, so they only show under All Classes.
    final requests = scope != null ? <ChatLink>[] : _links.where((l) => l.isPending).toList();
    final accepted = _links
        .where((l) => l.isAccepted && (scope == null || scope.contains(l.childId)))
        .toList();

    if (scope != null && accepted.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const SizedBox(height: 40),
            const Center(child: Text('💬', style: TextStyle(fontSize: 56))),
            const SizedBox(height: 16),
            Text('No conversations in this group',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(Color(0xFF333333)))),
            const SizedBox(height: 8),
            Text(
              'None of the students in this group have a connected parent yet. Pick "All Classes" to see every conversation and request.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15, height: 1.5, color: ThemedColors.fg(Color(0xFF6B7280))),
            ),
          ],
        ),
      );
    }

    if (requests.isEmpty && accepted.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const SizedBox(height: 40),
            const Center(child: Text('💬', style: TextStyle(fontSize: 56))),
            const SizedBox(height: 16),
            Text('No parents connected yet',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(Color(0xFF333333)))),
            const SizedBox(height: 8),
            Text(
              'When a parent sends you a request it will appear here. Make sure your profile is listed in the parent directory so parents can find you.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15, height: 1.5, color: ThemedColors.fg(Color(0xFF6B7280))),
            ),
            const SizedBox(height: 24),
            Center(
              child: ElevatedButton.icon(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.teacherProfile),
                icon: const Icon(Icons.person_outline),
                label: const Text('Open my profile'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                  foregroundColor: ThemedColors.fg(Colors.white),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          if (requests.isNotEmpty) ...[
            _sectionLabel('Requests (${requests.length})'),
            for (final l in requests) _requestCard(l),
            const SizedBox(height: 8),
          ],
          if (accepted.isNotEmpty) ...[
            _sectionLabel('Conversations'),
            for (final l in accepted) _conversationCard(l),
          ],
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
    child: Text(text.toUpperCase(),
        style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: ThemedColors.fg(Color(0xFF9CA3AF)))),
  );

  BoxDecoration _cardDecoration({Color? border}) => BoxDecoration(
    color: ThemedColors.bg(Colors.white),
    borderRadius: BorderRadius.circular(16),
    border: border == null ? null : Border.all(color: border, width: 2),
    boxShadow: [
      BoxShadow(
          color: ThemedColors.bg(Colors.black).withOpacity(0.06),
          blurRadius: 8,
          offset: const Offset(0, 2)),
    ],
  );

  Widget _avatar(String emoji, {bool highlight = false, String? url}) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      color: highlight ? const Color(0xFFE0E7FF) : const Color(0xFFF3F4F6),
      shape: BoxShape.circle,
      image: url != null
          ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)
          : null,
    ),
    child: url != null
        ? null
        : Center(child: Text(emoji, style: const TextStyle(fontSize: 24))),
  );

  Widget _requestCard(ChatLink l) {
    final busy = _busy.contains(l.linkId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(border: const Color(0xFFE0E7FF)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _avatar('👤', highlight: true, url: l.parentAvatarUrl),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.parentName,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(Color(0xFF333333)))),
                      const SizedBox(height: 2),
                      Text('wants to connect for ${l.childEmoji} ${l.childName}',
                          style: TextStyle(
                              fontSize: 13, color: ThemedColors.fg(Color(0xFF6B7280)))),
                    ],
                  ),
                ),
                Text(_timeLabel(l.createdAt),
                    style: TextStyle(
                        fontSize: 12, color: ThemedColors.fg(Color(0xFF9CA3AF)))),
              ],
            ),
            if (l.requestNote != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('"${l.requestNote}"',
                    style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        fontStyle: FontStyle.italic,
                        color: ThemedColors.fg(Color(0xFF4B5563)))),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : () => _decline(l),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ThemedColors.fg(const Color(0xFF6B7280)),
                      side: BorderSide(color: ThemedColors.line(Color(0xFFE2E8F0)), width: 2),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Decline',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: busy
                        ? null
                        : () => _respond(l, 'accept',
                        'Connected with ${l.parentName}'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                      foregroundColor: ThemedColors.fg(Colors.white),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: busy
                        ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                        : const Text('Accept',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _conversationCard(ChatLink l) {
    final unread = l.unreadCount > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _open = l),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardDecoration(
                border: unread ? const Color(0xFFE0E7FF) : null),
            child: Row(
              children: [
                _avatar('👤', highlight: unread, url: l.parentAvatarUrl),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.parentName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight:
                              unread ? FontWeight.w700 : FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      Text('Parent of ${l.childEmoji} ${l.childName}',
                          style: TextStyle(
                              fontSize: 12, color: ThemedColors.fg(Color(0xFF9CA3AF)))),
                      const SizedBox(height: 4),
                      Text(
                          l.lastPreview.isNotEmpty
                              ? l.lastPreview
                              : 'No messages yet',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                              unread ? FontWeight.w600 : FontWeight.w400,
                              color: unread
                                  ? const Color(0xFF4B5563)
                                  : const Color(0xFF6B7280))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_timeLabel(l.lastAt),
                        style: TextStyle(
                            fontSize: 12, color: ThemedColors.fg(Color(0xFF9CA3AF)))),
                    const SizedBox(height: 6),
                    if (unread)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFEF4444)),
                            borderRadius: BorderRadius.circular(999)),
                        child: Text('${l.unreadCount}',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: ThemedColors.fg(Colors.white))),
                      )
                    else
                      const SizedBox(height: 18),
                  ],
                ),
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert,
                      size: 20, color: ThemedColors.fg(Color(0xFF9CA3AF))),
                  onSelected: (v) {
                    if (v == 'remove') _remove(l);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'remove', child: Text('Remove connection')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}