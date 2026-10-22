import 'package:flutter/material.dart';
import 'teacher_chat_room.dart';
import '../../screens/teacher/broadcast_compose_screen.dart';

import '../../theme/themed_colors.dart';
class ParentMessage {
  final String id;
  final String parentName;
  final String studentName;
  final String? preview;
  final String? lastMessage;
  final String? subtitle;
  final String time;
  final String? timestamp;
  final String avatar;
  final bool hasUnread;
  final int? unreadCount;

  const ParentMessage({
    required this.id,
    required this.parentName,
    required this.studentName,
    this.preview,
    this.lastMessage,
    this.subtitle,
    required this.time,
    this.timestamp,
    required this.avatar,
    this.hasUnread = false,
    this.unreadCount,
  });
}

class TeacherInboxScreen extends StatelessWidget {
  final void Function(ParentMessage parent) onSelectParent;
  final VoidCallback? onBack;

  const TeacherInboxScreen({
    super.key,
    required this.onSelectParent,
    this.onBack,
  });

  static const List<ParentMessage> _messages = [
    ParentMessage(
      id: '1',
      parentName: 'Sarah Williams',
      studentName: "Alex's Mom",
      preview: "Can we schedule a meeting to discuss Alex's progress?",
      time: '2h ago',
      avatar: '👩',
      hasUnread: true,
    ),
    ParentMessage(
      id: '2',
      parentName: 'John Martinez',
      studentName: "Emma's Dad",
      preview: 'Thank you for the feedback on the assessment',
      time: '5h ago',
      avatar: '👨',
      hasUnread: false,
    ),
    ParentMessage(
      id: '3',
      parentName: 'Lisa Chen',
      studentName: "Michael's Mom",
      preview: 'I have some questions about the reading module...',
      time: '1d ago',
      avatar: '👩',
      hasUnread: true,
    ),
    ParentMessage(
      id: '4',
      parentName: 'David Thompson',
      studentName: "Sophie's Dad",
      preview: "Sophie loved today's phonics activity!",
      time: '2d ago',
      avatar: '👨',
      hasUnread: false,
    ),
    ParentMessage(
      id: '5',
      parentName: 'Maria Rodriguez',
      studentName: "Carlos's Mom",
      preview: 'Is there extra practice material available for...',
      time: '3d ago',
      avatar: '👩',
      hasUnread: false,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFFAFAFA)),
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              color: ThemedColors.bg(Colors.white),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () {
                      if (onBack != null) {
                        onBack!();
                      } else {
                        Navigator.pop(context);
                      }
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.arrow_back,
                          size: 20, color: ThemedColors.fg(const Color(0xFF6366F1))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '💬 Messages',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: ThemedColors.fg(const Color(0xFF333333)),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Parent Communications',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: ThemedColors.fg(const Color(0xFF6B7280)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // New Message Button
                  GestureDetector(
                    onTap: () {
                      Navigator.pushNamed(
                        context,
                        '/broadcast-compose',
                        arguments: {
                          'parentIds': ['1', '2', '3', '4'],
                        },
                      );
                    },
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: ThemedColors.bg(const Color(0xFF6366F1)),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add, size: 20, color: ThemedColors.fg(Colors.white)),
                          const SizedBox(width: 8),
                          Text(
                            'New Message',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Message List
                  ..._messages.map((message) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GestureDetector(
                      onTap: () => onSelectParent(message),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(Colors.white),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: ThemedColors.bg(Colors.black).withValues(alpha: 0.08),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            // Avatar
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: message.hasUnread
                                    ? ThemedColors.bg(const Color(0xFFE0E7FF))
                                    : ThemedColors.bg(const Color(0xFFF3F4F6)),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  message.avatar,
                                  style: const TextStyle(fontSize: 24),
                                ),
                              ),
                            ),

                            const SizedBox(width: 12),

                            // Content
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        message.parentName,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: message.hasUnread
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: ThemedColors.fg(const Color(0xFF333333)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '(${message.studentName})',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    message.preview ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: message.hasUnread
                                          ? FontWeight.w500
                                          : FontWeight.w400,
                                      color: message.hasUnread
                                          ? ThemedColors.fg(const Color(0xFF4B5563))
                                          : ThemedColors.fg(const Color(0xFF6B7280)),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(width: 8),

                            // Time + Unread
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  message.time,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                                  ),
                                ),
                                if (message.hasUnread) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: ThemedColors.bg(const Color(0xFFEF4444)),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}