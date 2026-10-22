import 'package:flutter/material.dart';
import 'dart:async';

import 'teacher_inbox_screen.dart';

import '../../theme/themed_colors.dart';
class ChatMessage {
  final int id;
  final String type;
  final String content;
  final String time;
  final bool hasImage;
  final bool hasAudio;
  final String? audioLabel;
  final String? audioDuration;
  final String? imageUrl;

  const ChatMessage({
    required this.id,
    required this.type,
    required this.content,
    required this.time,
    this.hasImage = false,
    this.hasAudio = false,
    this.audioLabel,
    this.audioDuration,
    this.imageUrl,
  });
}

class TeacherChatRoom extends StatefulWidget {
  final ParentMessage parent;
  final VoidCallback onBack;

  const TeacherChatRoom({
    super.key,
    required this.parent,
    required this.onBack,
  });

  @override
  State<TeacherChatRoom> createState() => _TeacherChatRoomState();
}

class _TeacherChatRoomState extends State<TeacherChatRoom> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _showAttachmentMenu = false;
  bool _isRecording = false;
  int _recordingDuration = 0;
  Timer? _recordingTimer;

  late List<ChatMessage> _chatMessages;

  @override
  void initState() {
    super.initState();
    _chatMessages = [
      const ChatMessage(
        id: 1,
        type: 'parent',
        content: "Hi! Can we discuss Alex's progress?",
        time: '10:20 AM',
      ),
      const ChatMessage(
        id: 2,
        type: 'teacher',
        content: 'Of course! Alex has been doing wonderfully. Let me share some details.',
        time: '10:22 AM',
      ),
      const ChatMessage(
        id: 3,
        type: 'teacher',
        content: '',
        time: '10:23 AM',
        hasAudio: true,
        audioLabel: 'Progress Update',
        audioDuration: '0:15s',
      ),
      const ChatMessage(
        id: 4,
        type: 'teacher',
        content: '',
        time: '10:24 AM',
        hasImage: true,
        imageUrl: 'https://images.unsplash.com/photo-1503676260728-1c00da094a0b?w=400&h=300&fit=crop',
      ),
      const ChatMessage(
        id: 5,
        type: 'parent',
        content: 'Thank you so much! This is very helpful.',
        time: '10:30 AM',
      ),
    ];
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _recordingTimer?.cancel();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _currentTime() {
    final now = TimeOfDay.now();
    final hour = now.hourOfPeriod == 0 ? 12 : now.hourOfPeriod;
    final period = now.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:${now.minute.toString().padLeft(2, '0')} $period';
  }

  void _handleSendMessage() {
    if (_messageController.text.trim().isEmpty) return;
    setState(() {
      _chatMessages = [
        ..._chatMessages,
        ChatMessage(
          id: _chatMessages.length + 1,
          type: 'teacher',
          content: _messageController.text,
          time: _currentTime(),
        ),
      ];
      _messageController.clear();
    });
    _scrollToBottom();
  }

  void _handleToggleRecording() {
    if (!_isRecording) {
      setState(() {
        _isRecording = true;
        _recordingDuration = 0;
      });
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _recordingDuration++);
      });
    } else {
      _recordingTimer?.cancel();
      final duration = _recordingDuration;
      setState(() {
        _chatMessages = [
          ..._chatMessages,
          ChatMessage(
            id: _chatMessages.length + 1,
            type: 'teacher',
            content: '',
            time: _currentTime(),
            hasAudio: true,
            audioLabel: 'Voice Message',
            audioDuration: '0:${duration.toString().padLeft(2, '0')}s',
          ),
        ];
        _isRecording = false;
        _recordingDuration = 0;
      });
      _scrollToBottom();
    }
  }

  String _formatRecordingTime(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String _todayLabel() {
    final now = DateTime.now();
    const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F1E8)),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Header
                Container(
                  color: ThemedColors.bg(Colors.white),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: widget.onBack,
                        child: Icon(Icons.arrow_back,
                            size: 24, color: ThemedColors.fg(const Color(0xFF2D3748))),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFE0E7FF)),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            widget.parent.avatar,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.parent.parentName,
                            style: TextStyle(
                              color: ThemedColors.fg(const Color(0xFF333333)),
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Teacher Consultation',
                            style: TextStyle(
                              fontSize: 14,
                              color: ThemedColors.fg(const Color(0xFF6B7280)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Messages
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(24),
                    itemCount: _chatMessages.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Center(
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 24),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 8),
                            decoration: BoxDecoration(
                              color: ThemedColors.bg(const Color(0xFFE2E8F0)),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _todayLabel(),
                              style: TextStyle(
                                fontSize: 14,
                                color: ThemedColors.fg(const Color(0xFF718096)),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        );
                      }

                      final msg = _chatMessages[index - 1];
                      final isTeacher = msg.type == 'teacher';

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: isTeacher
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: isTeacher
                                  ? MainAxisAlignment.end
                                  : MainAxisAlignment.start,
                              children: [
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth:
                                    MediaQuery.of(context).size.width * 0.8,
                                  ),
                                  child: _buildMessageBubble(msg, isTeacher),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Padding(
                              padding: EdgeInsets.only(
                                left: isTeacher ? 0 : 12,
                                right: isTeacher ? 12 : 0,
                              ),
                              child: Text(
                                msg.time,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Recording Indicator
                if (_isRecording)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    color: ThemedColors.bg(const Color(0xFFFEF2F2)),
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFEF4444)),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Recording',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF991B1B)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatRecordingTime(_recordingDuration),
                          style: TextStyle(
                            fontSize: 14,
                            color: ThemedColors.fg(const Color(0xFF991B1B)),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Input Bar
                Container(
                  color: ThemedColors.bg(Colors.white),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => setState(
                                () => _showAttachmentMenu = !_showAttachmentMenu),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              '+',
                              style: TextStyle(
                                fontSize: 22,
                                color: ThemedColors.fg(const Color(0xFF6B7280)),
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0))),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _messageController,
                                  onSubmitted: (_) => _handleSendMessage(),
                                  decoration: const InputDecoration(
                                    hintText: 'Type a message...',
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                  ),
                                  style: const TextStyle(fontSize: 15),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Icon(Icons.bar_chart,
                                    size: 20, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: _handleToggleRecording,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _isRecording
                                ? ThemedColors.bg(const Color(0xFFFEE2E2))
                                : ThemedColors.bg(const Color(0xFFF3F4F6)),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.mic,
                            size: 20,
                            color: _isRecording
                                ? ThemedColors.fg(const Color(0xFFEF4444))
                                : ThemedColors.fg(const Color(0xFF6B7280)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: _isRecording
                            ? _handleToggleRecording
                            : _handleSendMessage,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFF6366F1)),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.send,
                              size: 20, color: ThemedColors.fg(Colors.white)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Attachment Bottom Sheet
            if (_showAttachmentMenu) ...[
              GestureDetector(
                onTap: () => setState(() => _showAttachmentMenu = false),
                child: Container(
                  color: ThemedColors.bg(Colors.black).withValues(alpha: 0.4),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(Colors.white),
                    borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 48,
                        height: 4,
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 24),
                      _AttachmentOption(
                        icon: Icons.camera_alt_outlined,
                        iconBgColor: ThemedColors.bg(const Color(0xFFE3F2FD)),
                        iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
                        title: 'Camera',
                        subtitle: 'Take a photo',
                        onTap: () =>
                            setState(() => _showAttachmentMenu = false),
                      ),
                      const SizedBox(height: 12),
                      _AttachmentOption(
                        icon: Icons.image_outlined,
                        iconBgColor: ThemedColors.bg(const Color(0xFFFEF3C7)),
                        iconColor: ThemedColors.bg(const Color(0xFFF59E0B)),
                        title: 'Photo Library',
                        subtitle: 'Choose from gallery',
                        onTap: () =>
                            setState(() => _showAttachmentMenu = false),
                      ),
                      const SizedBox(height: 16),
                      GestureDetector(
                        onTap: () =>
                            setState(() => _showAttachmentMenu = false),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Center(
                            child: Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: ThemedColors.fg(const Color(0xFF6B7280)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg, bool isTeacher) {
    if (msg.hasAudio && msg.content.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isTeacher ? ThemedColors.bg(const Color(0xFF6366F1)) : ThemedColors.bg(const Color(0xFFE8E8E8)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow,
                size: 24,
                color: isTeacher ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF6366F1))),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  msg.audioLabel ?? 'Voice Message',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color:
                    isTeacher ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
                Text(
                  msg.audioDuration ?? '0:00s',
                  style: TextStyle(
                    fontSize: 12,
                    color: isTeacher
                        ? ThemedColors.fg(Colors.white).withValues(alpha: 0.7)
                        : ThemedColors.fg(const Color(0xFF6B7280)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (msg.hasImage && msg.content.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: msg.imageUrl != null
            ? Image.network(
          msg.imageUrl!,
          width: double.infinity,
          height: 200,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            width: 200,
            height: 150,
            color: ThemedColors.bg(const Color(0xFFF7FAFC)),
            child: Center(
              child: Icon(Icons.image_outlined,
                  size: 40, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
            ),
          ),
        )
            : Container(
          width: 160,
          height: 100,
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFF7FAFC)),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: ThemedColors.line(const Color(0xFFCBD5E0)),
                style: BorderStyle.solid),
          ),
          child: Center(
            child: Text('Image',
                style: TextStyle(
                    fontSize: 12, color: ThemedColors.fg(const Color(0xFF718096)))),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color:
        isTeacher ? ThemedColors.bg(const Color(0xFF6366F1)) : ThemedColors.bg(const Color(0xFFE8E8E8)),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: isTeacher
              ? const Radius.circular(20)
              : const Radius.circular(4),
          bottomRight: isTeacher
              ? const Radius.circular(4)
              : const Radius.circular(20),
        ),
      ),
      child: Text(
        msg.content,
        style: TextStyle(
          fontSize: 15,
          height: 1.5,
          color: isTeacher ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF333333)),
        ),
      ),
    );
  }
}

class _AttachmentOption extends StatelessWidget {
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AttachmentOption({
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: ThemedColors.bg(const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: iconBgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 24, color: iconColor),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: ThemedColors.fg(const Color(0xFF6B7280)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}