import 'package:flutter/material.dart';
import '../screens/teacher/teacher_inbox_screen.dart';
import '../screens/teacher/teacher_chat_room.dart';
import '../screens/teacher/broadcast_compose_screen.dart';

import '../theme/themed_colors.dart';
class TeacherMessagesTab extends StatefulWidget {
  final VoidCallback? onBack;
  final ParentMessage? initialParent;

  const TeacherMessagesTab({
    super.key,
    this.onBack,
    this.initialParent,
  });

  @override
  State<TeacherMessagesTab> createState() => _TeacherMessagesTabState();
}

class _TeacherMessagesTabState extends State<TeacherMessagesTab> {
  late String _view;
  ParentMessage? _selectedParent;
  String _searchQuery = '';
  bool _isDeepLink = false;
  List<String> _selectedParentIds = ['1'];
  bool _selectAll = false;
  bool _chatOpenedFromSelector = false;

  final List<Map<String, dynamic>> _parentsList = [
    {
      'id': '1',
      'parentName': 'Sarah Williams',
      'studentName': 'Alex',
      'subtitle': "Alex's Mom",
      'lastMessage': 'Thank you for the update!',
      'timestamp': '10:30 AM',
      'unreadCount': 0,
      'avatar': '👩',
      'time': '10:30 AM',
    },
    {
      'id': '2',
      'parentName': 'Michael Brown',
      'studentName': 'Emma',
      'subtitle': "Emma's Dad",
      'lastMessage': 'Can we schedule a meeting?',
      'timestamp': 'Yesterday',
      'unreadCount': 2,
      'avatar': '👨',
      'time': 'Yesterday',
    },
    {
      'id': '3',
      'parentName': 'Jessica Davis',
      'studentName': 'Liam',
      'subtitle': "Liam's Mom",
      'lastMessage': 'Sounds good, thanks!',
      'timestamp': '2 days ago',
      'unreadCount': 0,
      'avatar': '👩',
      'time': '2 days ago',
    },
    {
      'id': '4',
      'parentName': 'David Wilson',
      'studentName': 'Sophia',
      'subtitle': "Sophia's Dad",
      'lastMessage': 'How is Sophia progressing?',
      'timestamp': '3 days ago',
      'unreadCount': 1,
      'avatar': '👨',
      'time': '3 days ago',
    },
  ];

  @override
  void initState() {
    super.initState();
    _selectedParent = widget.initialParent;
    _view = widget.initialParent != null ? 'chat' : 'inbox';
    _isDeepLink = widget.initialParent != null;
  }

  List<Map<String, dynamic>> get _filteredParents =>
      _parentsList
          .where((p) =>
      (p['parentName'] as String)
          .toLowerCase()
          .contains(_searchQuery.toLowerCase()) ||
          (p['studentName'] as String)
              .toLowerCase()
              .contains(_searchQuery.toLowerCase()))
          .toList();

  ParentMessage _toParentMessage(Map<String, dynamic> p) =>
      ParentMessage(
        id: p['id'],
        parentName: p['parentName'],
        studentName: p['subtitle'],
        avatar: p['avatar'],
        time: p['time'],
        preview: p['lastMessage'],
        hasUnread: (p['unreadCount'] as num).toInt() > 0,
        unreadCount: (p['unreadCount'] as num).toInt(),
      );

  void _handleSelectParent(Map<String, dynamic> parent) {
    setState(() {
      _selectedParent = _toParentMessage(parent);
      _view = 'chat';
      _isDeepLink = false;
      _chatOpenedFromSelector = false;
    });
  }

  void _handleBackToInbox() {
    setState(() {
      _view = 'inbox';
      _selectedParent = null;
    });
  }

  void _toggleParentSelection(String id) {
    setState(() {
      if (_selectedParentIds.contains(id)) {
        _selectedParentIds = _selectedParentIds.where((i) => i != id).toList();
      } else {
        _selectedParentIds = [..._selectedParentIds, id];
      }
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectAll) {
        _selectedParentIds = [];
        _selectAll = false;
      } else {
        _selectedParentIds =
            _filteredParents.map((p) => p['id'] as String).toList();
        _selectAll = true;
      }
    });
  }

  void _handleProceedToChat() {
    if (_selectedParentIds.length == 1) {
      final parent = _parentsList.firstWhere(
              (p) => p['id'] == _selectedParentIds[0],
          orElse: () => _parentsList.first);
      setState(() {
        _selectedParent = _toParentMessage(parent);
        _view = 'chat';
        _chatOpenedFromSelector = true;
      });
    } else {
      setState(() => _view = 'broadcast');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_view == 'chat') {
            setState(() { _view = 'inbox'; _selectedParent = null; });
          } else if (_view == 'selector' || _view == 'broadcast') {
            setState(() { _view = 'inbox'; _searchQuery = ''; _selectedParentIds = ['1']; _selectAll = false; });
          } else {
            widget.onBack?.call();
          }
        },
        child: Builder(builder: (context) {
          if (_view == 'chat' && _selectedParent != null) {
            VoidCallback handleChatBack;
            if (_isDeepLink && widget.onBack != null) {
              handleChatBack = widget.onBack!;
            } else if (_chatOpenedFromSelector) {
              handleChatBack = () =>
                  setState(() {
                    _view = 'selector';
                    _chatOpenedFromSelector = false;
                  });
            } else {
              handleChatBack = _handleBackToInbox;
            }

            return TeacherChatRoom(
              parent: _selectedParent!,
              onBack: handleChatBack,
            );
          }

          if (_view == 'selector') return _buildSelector(context);
          if (_view == 'broadcast') return _buildBroadcastPlaceholder();

          return _buildInbox();
        }),
      ),
    );
  }

  Widget _buildInbox() {
    return Column(
      children: [
        // Header
        Container(
          color: ThemedColors.bg(Colors.white),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.onBack != null)
                    GestureDetector(
                      onTap: () {
                        print('BACK TAPPED');
                        print('onBack is null: ${widget.onBack == null}');
                        widget.onBack?.call();
                      },
                      child: Icon(Icons.arrow_back,
                          size: 24, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                    ),
                  if (widget.onBack != null) const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '💬 Messages',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(const Color(0xFF333333)),
                      ),
                    ),
                  ),
                  if (widget.onBack != null) const SizedBox(width: 32),
                ],
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => setState(() => _view = 'selector'),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFF6366F1)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add, color: ThemedColors.fg(Colors.white), size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'New Message',
                        style: TextStyle(
                          color: ThemedColors.fg(Colors.white),
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // List
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _parentsList.length,
            itemBuilder: (context, index) {
              final parent = _parentsList[index];
              final hasUnread = (parent['unreadCount'] as num).toInt() > 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GestureDetector(
                  onTap: () => _handleSelectParent(parent),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(Colors.white),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: hasUnread
                            ? ThemedColors.line(const Color(0xFFE0E7FF))
                            : ThemedColors.line(const Color(0xFFE5E7EB)),
                        width: hasUnread ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: hasUnread
                                ? ThemedColors.bg(const Color(0xFFE0E7FF))
                                : ThemedColors.bg(const Color(0xFFF3F4F6)),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(parent['avatar'],
                                style: const TextStyle(fontSize: 24)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        parent['parentName'],
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: hasUnread
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: ThemedColors.fg(const Color(0xFF333333)),
                                        ),
                                      ),
                                      Text(
                                        parent['subtitle'],
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: ThemedColors.fg(const Color(0xFF6B7280)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    parent['timestamp'],
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: hasUnread
                                          ? ThemedColors.fg(const Color(0xFF6366F1))
                                          : ThemedColors.fg(const Color(0xFF9CA3AF)),
                                      fontWeight: hasUnread
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      parent['lastMessage'],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: hasUnread
                                            ? ThemedColors.fg(const Color(0xFF333333))
                                            : ThemedColors.fg(const Color(0xFF9CA3AF)),
                                        fontWeight: hasUnread
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  if (hasUnread)
                                    Container(
                                      width: 24,
                                      height: 24,
                                      margin: const EdgeInsets.only(left: 8),
                                      decoration: BoxDecoration(
                                        color: ThemedColors.bg(const Color(0xFF6366F1)),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Text(
                                          '${parent['unreadCount']}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: ThemedColors.fg(Colors.white),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSelector(BuildContext context) {
    return Column(
      children: [
        // Header
        Container(
          color: ThemedColors.bg(Colors.white),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() {
                      _view = 'inbox';
                      _searchQuery = '';
                      _selectedParentIds = ['1'];
                      _selectAll = false;
                    }),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      child: Icon(Icons.arrow_back,
                          size: 24, color: ThemedColors.fg(const Color(0xFF2D3748))),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Select Recipient',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(const Color(0xFF333333)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                ),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Icon(Icons.search,
                          size: 20, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                    ),
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: const InputDecoration(
                          hintText: '🔍 Search parents...',
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12, vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Select All
        GestureDetector(
          onTap: _toggleSelectAll,
          child: Container(
            color: ThemedColors.bg(const Color(0xFFEFF6FF)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFDBEAFE)),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: ThemedColors.line(const Color(0xFF93C5FD)), width: 2),
                  ),
                  child: Icon(Icons.people,
                      size: 24, color: ThemedColors.fg(const Color(0xFF3B82F6))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Select All Parents',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(const Color(0xFF6366F1)))),
                      Text('Broadcast to entire class',
                          style: TextStyle(
                              fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                ),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: _selectAll
                        ? ThemedColors.bg(const Color(0xFF6366F1))
                        : ThemedColors.bg(Colors.white),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _selectAll
                          ? ThemedColors.line(const Color(0xFF6366F1))
                          : ThemedColors.line(const Color(0xFFD1D5DB)),
                      width: 2,
                    ),
                  ),
                  child: _selectAll
                      ? Icon(Icons.check,
                      size: 16, color: ThemedColors.fg(Colors.white))
                      : null,
                ),
              ],
            ),
          ),
        ),

        // Parents List
        Expanded(
          child: ListView.builder(
            itemCount: _filteredParents.length,
            itemBuilder: (context, index) {
              final parent = _filteredParents[index];
              final isSelected =
              _selectedParentIds.contains(parent['id'] as String);
              return GestureDetector(
                onTap: () =>
                    _toggleParentSelection(parent['id'] as String),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border(
                        bottom:
                        BorderSide(color: ThemedColors.line(const Color(0xFFF3F4F6)))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? ThemedColors.bg(const Color(0xFFE0E7FF))
                              : ThemedColors.bg(const Color(0xFFF3F4F6)),
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(
                              color: ThemedColors.line(const Color(0xFFC7D2FE)),
                              width: 2)
                              : null,
                        ),
                        child: Center(
                          child: Text(parent['avatar'],
                              style: const TextStyle(fontSize: 24)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              parent['parentName'],
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: ThemedColors.fg(const Color(0xFF333333)),
                              ),
                            ),
                            Text(
                              parent['subtitle'],
                              style: TextStyle(
                                  fontSize: 14,
                                  color: ThemedColors.fg(const Color(0xFF6B7280))),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? ThemedColors.bg(const Color(0xFF6366F1))
                              : ThemedColors.bg(Colors.white),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? ThemedColors.line(const Color(0xFF6366F1))
                                : ThemedColors.line(const Color(0xFFD1D5DB)),
                            width: 2,
                          ),
                        ),
                        child: isSelected
                            ? Icon(Icons.check,
                            size: 16, color: ThemedColors.fg(Colors.white))
                            : null,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Footer
        if (_selectedParentIds.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
            ),
            child: GestureDetector(
              onTap: _handleProceedToChat,
              child: Container(
                height: 56,
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFF6366F1)),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Write Message (${_selectedParentIds.length} Selected)',
                      style: TextStyle(
                        color: ThemedColors.fg(Colors.white),
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.arrow_forward,
                        color: ThemedColors.fg(Colors.white), size: 20),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBroadcastPlaceholder() {
    return BroadcastComposeScreen(
      parentIds: const ['1', '2', '3', '4'],
      onBack: () => setState(() => _view = 'selector'),
      onSendComplete: () => setState(() => _view = 'selector'),
    );
  }
}