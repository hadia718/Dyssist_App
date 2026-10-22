import 'package:flutter/material.dart';

import '../../theme/themed_colors.dart';
class TeacherProfileScreen extends StatefulWidget {
  const TeacherProfileScreen({super.key});

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  bool _showPhotoOptions = false;
  String? _profilePhoto =
      'https://images.unsplash.com/photo-1758685848226-eedca8f6bce7?w=400';

  final _nameCtrl       = TextEditingController(text: 'Ms. Thompson');
  final _emailCtrl      = TextEditingController(text: 'teacher@school.edu');
  final _phoneCtrl      = TextEditingController(text: '+1 (555) 987-6543');
  final _schoolCtrl     = TextEditingController(text: 'Lincoln Elementary School');
  final _subjectCtrl    = TextEditingController(text: 'Special Education');
  final _experienceCtrl = TextEditingController(text: '8 years');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _schoolCtrl.dispose();
    _subjectCtrl.dispose();
    _experienceCtrl.dispose();
    super.dispose();
  }

  void _handleSave() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profile updated successfully!')),
    );
    Navigator.pop(context);
  }

  void _handlePhotoUpload(String type) {
    setState(() {
      _profilePhoto = type == 'gallery'
          ? 'https://images.unsplash.com/photo-1623594675959-02360202d4d6?w=400'
          : 'https://images.unsplash.com/photo-1438761681033-6461ffad8d80?w=400';
      _showPhotoOptions = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF0F4F8)),
      body: Stack(
        children: [
          Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
                  child: Column(
                    children: [
                      _buildPhotoCard(),
                      const SizedBox(height: 16),
                      _buildPersonalInfoCard(),
                      const SizedBox(height: 16),
                      _buildProfessionalInfoCard(),
                      const SizedBox(height: 24),
                      _buildActionButtons(context),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_showPhotoOptions) _buildPhotoDialog(),
        ],
      ),
    );
  }

  // ─── Header ───────────────────────────────────────────────
  Widget _buildHeader(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6)), ThemedColors.bg(const Color(0xFFEC4899))],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 52, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white).withOpacity(0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_back, color: ThemedColors.fg(Colors.white), size: 18),
                  const SizedBox(width: 6),
                  Text('Back',
                      style: TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 14)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Teacher Profile',
              style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(Colors.white))),
          const SizedBox(height: 6),
          Text(
            'Manage your professional information and preferences',
            style: TextStyle(fontSize: 13, color: ThemedColors.fg(Colors.white70)),
          ),
        ],
      ),
    );
  }

  // ─── Photo card ───────────────────────────────────────────
  Widget _buildPhotoCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Profile Photo',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ThemedColors.line(const Color(0xFF6366F1)), width: 3),
                  color: ThemedColors.bg(const Color(0xFFE2E8F0)),
                ),
                child: _profilePhoto != null
                    ? ClipOval(
                  child: Image.network(_profilePhoto!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                          Icons.person,
                          size: 48,
                          color: ThemedColors.fg(const Color(0xFF94A3B8)))),
                )
                    : Icon(Icons.person,
                    size: 48, color: ThemedColors.fg(const Color(0xFF94A3B8))),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () =>
                          setState(() => _showPhotoOptions = true),
                      icon: const Icon(Icons.camera_alt, size: 20),
                      label: Text(_profilePhoto != null
                          ? 'Change Photo'
                          : 'Add Photo'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                        foregroundColor: ThemedColors.fg(Colors.white),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Upload a photo to personalize your account',
                      style: TextStyle(
                          fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Personal info card ───────────────────────────────────
  Widget _buildPersonalInfoCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Personal Information',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 20),
          _field('Full Name', _nameCtrl),
          const SizedBox(height: 16),
          _field('Email Address', _emailCtrl,
              keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 16),
          _field('Phone Number', _phoneCtrl,
              keyboardType: TextInputType.phone),
        ],
      ),
    );
  }

  // ─── Professional info card ───────────────────────────────
  Widget _buildProfessionalInfoCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Professional Information',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 20),
          _field('School Name', _schoolCtrl),
          const SizedBox(height: 16),
          _field('Subject / Specialty', _subjectCtrl),
          const SizedBox(height: 16),
          _field('Years of Experience', _experienceCtrl),
        ],
      ),
    );
  }

  // ─── Action buttons ───────────────────────────────────────
  Widget _buildActionButtons(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _handleSave,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Text('Save Changes',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(Colors.white))),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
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
        ),
      ],
    );
  }

  // ─── Photo dialog ─────────────────────────────────────────
  Widget _buildPhotoDialog() {
    return GestureDetector(
      onTap: () => setState(() => _showPhotoOptions = false),
      child: Container(
        color: ThemedColors.bg(Colors.black).withOpacity(0.5),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Choose Photo Source',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 20),
                  _photoOption(
                      Icons.photo_library_outlined, 'Choose from Gallery',
                          () => _handlePhotoUpload('gallery')),
                  const SizedBox(height: 12),
                  _photoOption(Icons.camera_alt_outlined, 'Take Photo',
                          () => _handlePhotoUpload('camera')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoOption(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: ThemedColors.fg(const Color(0xFF6366F1))),
            const SizedBox(width: 12),
            Text(label,
                style: TextStyle(
                    fontSize: 16, color: ThemedColors.fg(const Color(0xFF333333)))),
          ],
        ),
      ),
    );
  }

  // ─── Helpers ──────────────────────────────────────────────
  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(Colors.black).withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _field(String label, TextEditingController ctrl,
      {TextInputType? keyboardType}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 8),
        TextField(
          controller: ctrl,
          keyboardType: keyboardType,
          style: TextStyle(fontSize: 16, color: ThemedColors.fg(const Color(0xFF333333))),
          decoration: InputDecoration(
            contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: ThemedColors.line(const Color(0xFF6366F1)), width: 2),
            ),
            filled: true,
            fillColor: ThemedColors.bg(Colors.white),
          ),
        ),
      ],
    );
  }
}