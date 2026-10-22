import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

import '../../theme/themed_colors.dart';
class Parent {
  final String id;
  final String name;
  final String avatar;
  const Parent({required this.id, required this.name, required this.avatar});
}

class BroadcastComposeScreen extends StatefulWidget {
  final List<String> parentIds;
  final VoidCallback onBack;
  final VoidCallback onSendComplete;

  const BroadcastComposeScreen({
    super.key,
    required this.parentIds,
    required this.onBack,
    required this.onSendComplete,
  });

  @override
  State<BroadcastComposeScreen> createState() => _BroadcastComposeScreenState();
}

class _BroadcastComposeScreenState extends State<BroadcastComposeScreen> {
  static const List<Parent> allParents = [
    Parent(id: '1', name: 'Sarah Williams', avatar: '👩'),
    Parent(id: '2', name: 'Michael Brown', avatar: '👨'),
    Parent(id: '3', name: 'Jessica Davis', avatar: '👩'),
    Parent(id: '4', name: 'David Wilson', avatar: '👨'),
  ];

  late List<Parent> recipients;
  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();
  bool _showSuccessToast = false;
  bool _isAIEnhancing = false;
  bool _isRecording = false;

  @override
  void initState() {
    super.initState();
    recipients = allParents.where((p) => widget.parentIds.contains(p.id)).toList();
    if (recipients.isEmpty) recipients = List.from(allParents);
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _removeRecipient(String id) {
    setState(() => recipients.removeWhere((r) => r.id == id));
  }

  void _handleVoiceRecord() {
    setState(() => _isRecording = !_isRecording);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isRecording ? 'Recording started (demo)' : 'Recording stopped'),
        duration: const Duration(seconds: 2),
      ),
    );
    if (_isRecording) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _isRecording = false);
      });
    }
  }

  void _handleAIEnhance() {
    if (_messageController.text.trim().isEmpty || _isAIEnhancing) return;
    setState(() => _isAIEnhancing = true);
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      final sentences = _messageController.text.trim().split('. ');
      final enhanced = sentences
          .map((s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1))
          .join('. ');
      _messageController.text =
      'Dear Parents,\n\n$enhanced\n\nThank you for your continued support.\n\nBest regards,\nTeacher';
      setState(() => _isAIEnhancing = false);
    });
  }

  void _handleSend() {
    setState(() => _showSuccessToast = true);
    Future.delayed(const Duration(seconds: 2), () {
      widget.onSendComplete();
    });
  }

  bool get _isValid =>
      recipients.isNotEmpty && _messageController.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF3F4F6)),
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                _buildHeader(),
                Expanded(child: _buildComposeCanvas()),
                _buildFooter(),
              ],
            ),
          ),
          if (_showSuccessToast) _buildSuccessToast(),
        ],
      ),
    );
  }

  Widget _buildSuccessToast() {
    return Positioned(
      top: 60,
      left: 0,
      right: 0,
      child: Center(
        child: AnimatedOpacity(
          opacity: _showSuccessToast ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFF10B981)),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: ThemedColors.bg(const Color(0xFF10B981)).withOpacity(0.3),
                  blurRadius: 32,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('✅', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Text(
                  'Broadcast sent to ${recipients.length} parent${recipients.length != 1 ? 's' : ''}!',
                  style: TextStyle(
                    color: ThemedColors.fg(Colors.white),
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: ThemedColors.bg(Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: widget.onBack,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(Icons.arrow_back, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 24),
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'New Broadcast',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333)),
                    ),
                  ),
                  Text(
                    'Message will be sent individually',
                    style: TextStyle(
                      fontSize: 12,
                      color: ThemedColors.fg(const Color(0xFF6B7280)),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: recipients.isNotEmpty
                  ? recipients.map((r) => _buildRecipientPill(r)).toList()
                  : [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFFEE2E2)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'No recipients selected',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF991B1B)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecipientPill(Parent recipient) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFDBEAFE)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(recipient.avatar, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 6),
          Text(
            recipient.name.split(' ')[0],
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: ThemedColors.fg(const Color(0xFF1E40AF)),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => _removeRecipient(recipient.id),
            child: Icon(Icons.close, size: 16, color: ThemedColors.fg(const Color(0xFF1E40AF))),
          ),
        ],
      ),
    );
  }

  Widget _buildComposeCanvas() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: ThemedColors.bg(Colors.black).withOpacity(0.1),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _subjectController,
              decoration: InputDecoration(
                hintText: 'Subject (e.g., Tomorrow\'s Field Trip)...',
                border: InputBorder.none,
                hintStyle: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: ThemedColors.fg(const Color(0xFF6B7280)),
                ),
                contentPadding: EdgeInsets.zero,
              ),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: ThemedColors.fg(const Color(0xFF333333)),
              ),
            ),
            Divider(height: 24, color: ThemedColors.line(const Color(0xFFE5E7EB))),
            Expanded(
              child: TextField(
                controller: _messageController,
                maxLines: null,
                expands: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Write your announcement here...',
                  border: InputBorder.none,
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.6,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                ),
              ),
            ),
            Divider(height: 24, color: ThemedColors.line(const Color(0xFFE5E7EB))),
            Row(
              children: [
                _buildToolButton(
                  icon: Icons.attach_file,
                  label: 'Attach',
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('File picker coming soon'),
                          duration: Duration(seconds: 2)),
                    );
                  },
                ),
                const SizedBox(width: 8),
                _buildToolButton(
                  icon: _isRecording ? Icons.stop : Icons.mic,
                  label: _isRecording ? 'Stop' : 'Voice',
                  onTap: _handleVoiceRecord,
                  iconColor: _isRecording ? ThemedColors.bg(Colors.red) : ThemedColors.fg(const Color(0xFF6B7280)),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _handleAIEnhance,
                  child: AnimatedOpacity(
                    opacity: _messageController.text.trim().isEmpty ? 0.5 : 1.0,
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: _messageController.text.trim().isEmpty ||
                            _isAIEnhancing
                            ? ThemedColors.bg(const Color(0xFFF3F4F6))
                            : ThemedColors.bg(const Color(0xFFFEF3C7)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          _isAIEnhancing
                              ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: ThemedColors.bg(const Color(0xFF92400E)),
                            ),
                          )
                              : Icon(Icons.auto_awesome,
                              size: 16, color: ThemedColors.fg(const Color(0xFF92400E))),
                          const SizedBox(width: 6),
                          Text(
                            'AI Enhance',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(const Color(0xFF92400E)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color iconColor = const Color(0xFF6B7280),
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF6B7280)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isValid ? _handleSend : null,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                _isValid ? ThemedColors.bg(const Color(0xFF6366F1)) : ThemedColors.bg(const Color(0xFFE5E7EB)),
                foregroundColor:
                _isValid ? ThemedColors.bg(Colors.white) : ThemedColors.fg(const Color(0xFF9CA3AF)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.send, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    'Send to ${recipients.length} ${recipients.length == 1 ? 'Parent' : 'Parents'} →',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: 134,
            height: 5,
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFD1D5DB)),
              borderRadius: BorderRadius.circular(100),
            ),
          ),
        ],
      ),
    );
  }
}