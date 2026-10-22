import 'package:flutter/material.dart';
import 'dart:async';

import '../../theme/themed_colors.dart';
class _Message {
  final int id;
  final String type;
  final String content;
  final String time;
  final bool hasImage;
  final bool hasAudio;
  final String? audioLabel;
  final String? audioDuration;
  final String? imageUrl;

  const _Message({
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

class TeacherConsultationScreen extends StatefulWidget {
  final VoidCallback onBack;
  final bool hideBackButton;
  final String? teacherName;

  const TeacherConsultationScreen({
    super.key,
    required this.onBack,
    this.hideBackButton = false,
    this.teacherName,
  });

  @override
  State<TeacherConsultationScreen> createState() =>
      _TeacherConsultationScreenState();
}

class _TeacherConsultationScreenState
    extends State<TeacherConsultationScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _showAttachmentMenu = false;
  bool _showReportModal = false;
  bool _isRecording = false;
  int _recordingDuration = 0;
  Timer? _recordingTimer;

  late List<_Message> _chatMessages;

  @override
  void initState() {
    super.initState();
    _chatMessages = [
      const _Message(
        id: 1,
        type: 'teacher',
        content: 'Okay, here are some exercises for phonemic awareness this week',
        time: '10:30 AM',
      ),
      const _Message(
        id: 2,
        type: 'teacher',
        content: "Alex's latest handwriting sample",
        time: '10:31 AM',
      ),
      const _Message(
        id: 3,
        type: 'parent',
        content: 'Sounds good! How is Alex doing with letter formation?',
        time: '10:35 AM',
      ),
      const _Message(
        id: 4,
        type: 'teacher',
        content: "Alex's latest handwriting sample",
        time: '10:36 AM',
        hasImage: true,
      ),
      const _Message(
        id: 5,
        type: 'teacher',
        content: '',
        time: '10:37 AM',
        hasAudio: true,
        audioLabel: 'Progress Report',
        audioDuration: '0:15s',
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
        _Message(
          id: _chatMessages.length + 1,
          type: 'parent',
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
      _recordingTimer =
          Timer.periodic(const Duration(seconds: 1), (_) {
            setState(() => _recordingDuration++);
          });
    } else {
      _recordingTimer?.cancel();
      final duration = _recordingDuration;
      setState(() {
        _chatMessages = [
          ..._chatMessages,
          _Message(
            id: _chatMessages.length + 1,
            type: 'parent',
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

  void _handleShareReport() {
    setState(() {
      _chatMessages = [
        ..._chatMessages,
        _Message(
          id: _chatMessages.length + 1,
          type: 'parent',
          content: "Shared Alex's latest progress report 📊",
          time: _currentTime(),
        ),
      ];
      _showReportModal = false;
    });
    _scrollToBottom();
  }

  String _formatRecordingTime(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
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
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      if (!widget.hideBackButton)
                        GestureDetector(
                          onTap: widget.onBack,
                          child: Icon(Icons.arrow_back,
                              size: 24, color: ThemedColors.fg(const Color(0xFF2D3748))),
                        ),
                      if (!widget.hideBackButton) const SizedBox(width: 8),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFE0E7FF)),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: Text('👩‍🏫',
                              style: TextStyle(fontSize: 20)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.teacherName ?? 'Ms Sarah',
                            style: TextStyle(
                              color: ThemedColors.fg(const Color(0xFF333333)),
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Teacher Consultation',
                            style: TextStyle(
                                fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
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
                              'Monday, Feb 16',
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
                      final isParent = msg.type == 'parent';

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: isParent
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: isParent
                                  ? MainAxisAlignment.end
                                  : MainAxisAlignment.start,
                              children: [
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: MediaQuery.of(context)
                                        .size
                                        .width *
                                        0.8,
                                  ),
                                  child: _buildBubble(msg, isParent),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Padding(
                              padding: EdgeInsets.only(
                                left: isParent ? 0 : 12,
                                right: isParent ? 12 : 0,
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
                        onTap: () => setState(() =>
                        _showAttachmentMenu = !_showAttachmentMenu),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text('+',
                                style: TextStyle(
                                    fontSize: 22,
                                    color: ThemedColors.fg(const Color(0xFF6B7280)),
                                    fontWeight: FontWeight.w300)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                            borderRadius: BorderRadius.circular(999),
                            border:
                            Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0))),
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
                              GestureDetector(
                                onTap: () => setState(
                                        () => _showReportModal = true),
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Icon(Icons.bar_chart,
                                      size: 20,
                                      color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                                ),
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

            // Attachment Sheet
            if (_showAttachmentMenu) ...[
              GestureDetector(
                onTap: () =>
                    setState(() => _showAttachmentMenu = false),
                child: Container(
                    color: ThemedColors.bg(Colors.black).withValues(alpha: 0.4)),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(Colors.white),
                    borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24)),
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
                      _buildAttachOption(
                        icon: Icons.camera_alt_outlined,
                        iconBg: ThemedColors.bg(const Color(0xFFE3F2FD)),
                        iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
                        title: 'Camera',
                        subtitle: 'Take a photo',
                        onTap: () => setState(
                                () => _showAttachmentMenu = false),
                      ),
                      const SizedBox(height: 12),
                      _buildAttachOption(
                        icon: Icons.image_outlined,
                        iconBg: ThemedColors.bg(const Color(0xFFFEF3C7)),
                        iconColor: ThemedColors.bg(const Color(0xFFF59E0B)),
                        title: 'Photo Library',
                        subtitle: 'Choose from gallery',
                        onTap: () => setState(
                                () => _showAttachmentMenu = false),
                      ),
                      const SizedBox(height: 16),
                      GestureDetector(
                        onTap: () => setState(
                                () => _showAttachmentMenu = false),
                        child: Container(
                          width: double.infinity,
                          padding:
                          const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Center(
                            child: Text('Cancel',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: ThemedColors.fg(const Color(0xFF6B7280)))),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // Report Modal
            if (_showReportModal)
              GestureDetector(
                onTap: () =>
                    setState(() => _showReportModal = false),
                child: Container(
                  color: ThemedColors.bg(Colors.black).withValues(alpha: 0.5),
                  child: Center(
                    child: GestureDetector(
                      onTap: () {},
                      child: Container(
                        margin: const EdgeInsets.all(24),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(Colors.white),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: ThemedColors.bg(const Color(0xFFE3F2FD)),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.bar_chart,
                                  size: 32,
                                  color: ThemedColors.fg(const Color(0xFF6366F1))),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Share Progress Report?',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: ThemedColors.fg(const Color(0xFF333333)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              "Attach Alex's latest progress report to this conversation?",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                color: ThemedColors.fg(const Color(0xFF6B7280)),
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => setState(() =>
                                    _showReportModal = false),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      decoration: BoxDecoration(
                                        color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                                        borderRadius:
                                        BorderRadius.circular(12),
                                      ),
                                      child: Center(
                                        child: Text('Cancel',
                                            style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color:
                                                ThemedColors.fg(const Color(0xFF6B7280)))),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: _handleShareReport,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      decoration: BoxDecoration(
                                        color: ThemedColors.bg(const Color(0xFF6366F1)),
                                        borderRadius:
                                        BorderRadius.circular(12),
                                      ),
                                      child: Center(
                                        child: Text('Send',
                                            style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: ThemedColors.fg(Colors.white))),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBubble(_Message msg, bool isParent) {
    if (msg.hasAudio && msg.content.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isParent
              ? ThemedColors.bg(const Color(0xFF6366F1))
              : ThemedColors.bg(const Color(0xFFE8E8E8)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow,
                size: 24,
                color: isParent
                    ? ThemedColors.fg(Colors.white)
                    : ThemedColors.fg(const Color(0xFF6366F1))),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  msg.audioLabel ?? 'Voice Message',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isParent
                        ? ThemedColors.fg(Colors.white)
                        : ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
                Text(
                  msg.audioDuration ?? '0:00s',
                  style: TextStyle(
                    fontSize: 12,
                    color: isParent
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
            ? Image.network(msg.imageUrl!,
            width: double.infinity,
            height: 200,
            fit: BoxFit.cover)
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Handwriting',
                    style: TextStyle(
                        fontSize: 12,
                        color: ThemedColors.fg(const Color(0xFF718096)))),
                Text('Sample',
                    style: TextStyle(
                        fontSize: 12,
                        color: ThemedColors.fg(const Color(0xFF718096)))),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isParent
            ? ThemedColors.bg(const Color(0xFF6366F1))
            : ThemedColors.bg(const Color(0xFFE8E8E8)),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: isParent
              ? const Radius.circular(20)
              : const Radius.circular(4),
          bottomRight: isParent
              ? const Radius.circular(4)
              : const Radius.circular(20),
        ),
      ),
      child: Text(
        msg.content,
        style: TextStyle(
          fontSize: 15,
          height: 1.5,
          color:
          isParent ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF333333)),
        ),
      ),
    );
  }

  Widget _buildAttachOption({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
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
                color: iconBg,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 24, color: iconColor),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
                Text(subtitle,
                    style: TextStyle(
                        fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}