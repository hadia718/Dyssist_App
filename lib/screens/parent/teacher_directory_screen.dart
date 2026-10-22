import 'package:flutter/material.dart';
import '../../app_router.dart';

import '../../theme/themed_colors.dart';
// ─────────────────────────────────────────
// Data model
// ─────────────────────────────────────────
class TeacherContact {
  final String id;
  final String name;
  final String role;
  final bool hasUnread;

  const TeacherContact({
    required this.id,
    required this.name,
    required this.role,
    required this.hasUnread,
  });
}

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class TeacherDirectoryScreen extends StatelessWidget {
  const TeacherDirectoryScreen({super.key});

  static const _teachers = [
    TeacherContact(
      id: '1',
      name: 'Ms. Sarah',
      role: 'Reading Specialist',
      hasUnread: true,
    ),
    TeacherContact(
      id: '2',
      name: 'Mr. Johnson',
      role: '3rd Grade Homeroom',
      hasUnread: false,
    ),
    TeacherContact(
      id: '3',
      name: 'Ms. Rodriguez',
      role: 'Special Education',
      hasUnread: true,
    ),
  ];

  // Initials avatar color per teacher
  Color _avatarColor(String id) {
    switch (id) {
      case '1': return ThemedColors.fg(const Color(0xFF9B7BB3));
      case '2': return ThemedColors.bg(const Color(0xFF5B9BD5));
      case '3': return ThemedColors.bg(const Color(0xFF10B981));
      default:  return ThemedColors.bg(const Color(0xFF6366F1));
    }
  }

  String _initials(String name) {
    final parts = name.replaceAll('Ms. ', '').replaceAll('Mr. ', '').trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}';
    return parts[0][0];
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8FAFC)),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context),
            Divider(height: 1, color: ThemedColors.line(const Color(0xFFE5E7EB))),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                itemCount: _teachers.length,
                itemBuilder: (context, i) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _teacherCard(context, _teachers[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader(BuildContext context) {
    return Container(
      color: ThemedColors.bg(Colors.white),
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 16),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back,
                color: ThemedColors.fg(const Color(0xFF2D3748)), size: 24),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Messages',
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 2),
              Text("Alex's Support Team",
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TEACHER CARD
  // ─────────────────────────────────────────
  Widget _teacherCard(BuildContext context, TeacherContact teacher) {
    final color = _avatarColor(teacher.id);
    final initials = _initials(teacher.name);

    return Material(
      color: ThemedColors.bg(Colors.white),
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      shadowColor: ThemedColors.bg(Colors.black).withOpacity(0.08),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          // Navigate to chat room when built
          Navigator.pushNamed(
            context,
            AppRoutes.teacherConsultation,
            arguments: {'teacherName': teacher.name},
          );
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(Colors.black).withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Avatar with unread dot
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        initials,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                  if (teacher.hasUnread)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFEF4444)),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: ThemedColors.line(Colors.white), width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              // Name + role
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(teacher.name,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF333333)))),
                    const SizedBox(height: 4),
                    Text(teacher.role,
                        style: TextStyle(
                            fontSize: 14,
                            color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
              Icon(Icons.chevron_right,
                  color: ThemedColors.fg(const Color(0xFF9CA3AF)), size: 24),
            ],
          ),
        ),
      ),
    );
  }
}