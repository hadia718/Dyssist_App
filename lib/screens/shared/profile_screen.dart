// lib/screens/shared/profile_screen.dart

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:typed_data';
import '../../services/parent_profile_service.dart';

import '../../theme/themed_colors.dart';
class ProfileScreen extends StatefulWidget {
  final VoidCallback onBack;

  const ProfileScreen({super.key, required this.onBack});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Uint8List? _pickedPhotoBytes; // instant local preview
  String? _avatarUrl;           // saved photo from Supabase
  bool _uploadingPhoto = false;
  String _gender = 'prefer-not-to-say';
  DateTime _dateOfBirth = DateTime(1985, 6, 15);

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  final ImagePicker _picker = ImagePicker();


  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final data = await ParentProfileService.load();
      if (!mounted) return;
      if (data != null) {
        _nameController.text = data.name;
        _emailController.text = data.email;
        _phoneController.text = data.phone;
        _gender = data.gender;
        _avatarUrl = data.avatarUrl;
        if (data.dateOfBirth != null) _dateOfBirth = data.dateOfBirth!;
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    Navigator.pop(context); // close the bottom sheet
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes(); // works on web + Android
      if (!mounted) return;
      setState(() {
        _pickedPhotoBytes = bytes;
        _uploadingPhoto = true;
      });
      final isPng = image.name.toLowerCase().endsWith('.png');
      final url = await ParentProfileService.uploadAvatar(
        bytes,
        ext: isPng ? 'png' : 'jpg',
        mime: isPng ? 'image/png' : 'image/jpeg',
      );
      if (!mounted) return;
      setState(() => _avatarUrl = url);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not upload photo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: ThemedColors.bg(Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose Photo Source',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF333333)),
              ),
            ),
            const SizedBox(height: 24),
            _photoOptionTile(
              icon: Icons.upload,
              iconBg: ThemedColors.bg(const Color(0xFFEFF6FF)),
              iconColor: ThemedColors.bg(const Color(0xFF4A90E2)),
              title: 'Upload from Gallery',
              subtitle: 'Choose an existing photo',
              onTap: () => _pickImage(ImageSource.gallery),
            ),
            const SizedBox(height: 12),
            _photoOptionTile(
              icon: Icons.camera_alt,
              iconBg: ThemedColors.bg(const Color(0xFFF0FDF4)),
              iconColor: ThemedColors.bg(const Color(0xFF10B981)),
              title: 'Take Photo with Camera',
              subtitle: 'Capture a new photo',
              onTap: () => _pickImage(ImageSource.camera),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _photoOptionTile({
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
          color: ThemedColors.bg(Colors.white),
          border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
                const SizedBox(height: 2),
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

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.light(
            primary: ThemedColors.bg(const Color(0xFF667eea)),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  Future<void> _handleSave() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ParentProfileService.savePersonal(
        fullName: _nameController.text,
        phone: _phoneController.text,
        gender: _gender,
        dateOfBirth: _dateOfBirth,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated successfully!')),
      );
      widget.onBack();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save profile.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _formatDate(DateTime date) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F3F0)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _buildPhotoCard(),
                  const SizedBox(height: 16),
                  _buildPersonalInfoCard(),
                  const SizedBox(height: 16),
                  _buildActionButtons(),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ThemedColors.bg(const Color(0xFF667eea)),
            ThemedColors.bg(const Color(0xFF764ba2)),
            ThemedColors.bg(const Color(0xFFf093fb)),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: widget.onBack,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(Colors.white).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.arrow_back, color: ThemedColors.fg(Colors.white), size: 16),
                      const SizedBox(width: 6),
                      Text('Back',
                          style:
                          TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 13)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Profile Settings',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(Colors.white),
                  shadows: [
                    Shadow(
                        color: ThemedColors.bg(Colors.black26),
                        offset: const Offset(0, 2),
                        blurRadius: 4)
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Manage your personal information and preferences',
                style: TextStyle(
                  fontSize: 13,
                  color: ThemedColors.fg(Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Photo Card ────────────────────────────────────────────────────────────

  Widget _buildPhotoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Profile Photo',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          Row(
            children: [
              // Avatar
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (_pickedPhotoBytes == null && _avatarUrl == null)
                      ? ThemedColors.bg(const Color(0xFFE2E8F0))
                      : Colors.transparent,
                  border: Border.all(
                      color: ThemedColors.line(const Color(0xFF667eea)), width: 3),
                ),
                child: ClipOval(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_pickedPhotoBytes != null)
                        Image.memory(_pickedPhotoBytes!, fit: BoxFit.cover)
                      else if (_avatarUrl != null)
                        Image.network(_avatarUrl!, fit: BoxFit.cover)
                      else
                        Icon(Icons.person,
                            size: 48, color: ThemedColors.fg(const Color(0xFF94A3B8))),
                      if (_uploadingPhoto)
                        Container(
                          color: Colors.black38,
                          child: const Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 20),
              // Button + hint
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _uploadingPhoto ? null : _showPhotoOptions,
                      icon: const Icon(Icons.camera_alt, size: 18),
                      label: Text((_pickedPhotoBytes != null || _avatarUrl != null)
                          ? 'Change Photo'
                          : 'Add Photo'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ThemedColors.bg(const Color(0xFF667eea)),
                        foregroundColor: ThemedColors.fg(Colors.white),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        textStyle: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Upload a profile photo to personalize your account',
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

  // ── Personal Info Card ────────────────────────────────────────────────────

  Widget _buildPersonalInfoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Personal Information',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 20),
          _buildTextField('Full Name', _nameController),
          const SizedBox(height: 16),
          _buildTextField('Email Address', _emailController,
              keyboardType: TextInputType.emailAddress, readOnly: true),
          const SizedBox(height: 16),
          _buildTextField('Phone Number', _phoneController,
              keyboardType: TextInputType.phone),
          const SizedBox(height: 16),
          _buildGenderDropdown(),
          const SizedBox(height: 16),
          _buildDateOfBirth(),
        ],
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller,
      {TextInputType? keyboardType, bool readOnly = false}) {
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
          controller: controller,
          keyboardType: keyboardType,
          readOnly: readOnly,
          style: TextStyle(fontSize: 15, color: ThemedColors.fg(const Color(0xFF333333))),
          decoration: InputDecoration(
            contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
              BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
              BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
              BorderSide(color: ThemedColors.line(const Color(0xFF667eea)), width: 2),
            ),
            filled: true,
            fillColor: ThemedColors.bg(Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _buildGenderDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Gender',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
            borderRadius: BorderRadius.circular(12),
            color: ThemedColors.bg(Colors.white),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _gender,
              isExpanded: true,
              style: TextStyle(
                  fontSize: 15, color: ThemedColors.fg(const Color(0xFF333333))),
              items: const [
                DropdownMenuItem(value: 'male', child: Text('Male')),
                DropdownMenuItem(value: 'female', child: Text('Female')),
                DropdownMenuItem(
                    value: 'prefer-not-to-say',
                    child: Text('Prefer not to say')),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _gender = val);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateOfBirth() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Date of Birth',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _pickDate,
          child: Container(
            width: double.infinity,
            padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              border:
              Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
              borderRadius: BorderRadius.circular(12),
              color: ThemedColors.bg(Colors.white),
            ),
            child: Text(
              _formatDate(_dateOfBirth),
              style: TextStyle(
                  fontSize: 15, color: ThemedColors.fg(const Color(0xFF333333))),
            ),
          ),
        ),
      ],
    );
  }

  // ── Action Buttons ────────────────────────────────────────────────────────

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton(
            onPressed: _saving ? null : _handleSave,
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemedColors.bg(const Color(0xFF10B981)),
              foregroundColor: ThemedColors.fg(Colors.white),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              textStyle: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600),
            ),
            child: Text(_saving ? 'Saving…' : 'Save Changes'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton(
            onPressed: widget.onBack,
            style: OutlinedButton.styleFrom(
              foregroundColor: ThemedColors.fg(const Color(0xFF6B7280)),
              side: BorderSide(
                  color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              textStyle: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600),
            ),
            child: const Text('Cancel'),
          ),
        ),
      ],
    );
  }
}