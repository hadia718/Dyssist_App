import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/messaging_service.dart';
import '../../services/parent_profile_service.dart';
import '../../services/supabase_client.dart';

import '../../theme/themed_colors.dart';
class TeacherProfileScreen extends StatefulWidget {
  const TeacherProfileScreen({super.key});

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  final _nameCtrl = TextEditingController();
  final _schoolCtrl = TextEditingController();
  final _specializationCtrl = TextEditingController();
  final _qualificationsCtrl = TextEditingController();
  final _yearsCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  bool _showEmail = false;
  bool _showPhone = false;
  bool _listed = false;
  bool _accepting = true;

  Uint8List? _pickedPhotoBytes;
  String? _avatarUrl;
  bool _uploadingPhoto = false;
  final ImagePicker _picker = ImagePicker();

  String get _email => supabase.auth.currentUser?.email ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _schoolCtrl.dispose();
    _specializationCtrl.dispose();
    _qualificationsCtrl.dispose();
    _yearsCtrl.dispose();
    _bioCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final p = await MessagingService.loadMyTeacherProfile();
      final me = await ParentProfileService.load();
      if (!mounted) return;
      setState(() {
        _avatarUrl = me?.avatarUrl;
        _nameCtrl.text = p.fullName;
        _schoolCtrl.text = p.school ?? '';
        _specializationCtrl.text = p.specialization ?? '';
        _qualificationsCtrl.text = p.qualifications ?? '';
        _yearsCtrl.text = p.yearsExperience?.toString() ?? '';
        _bioCtrl.text = p.bio ?? '';
        _phoneCtrl.text = p.phone ?? '';
        _showEmail = p.showEmail;
        _showPhone = p.showPhone;
        _listed = p.isListed;
        _accepting = p.acceptingRequests;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = _msg(e);
      });
    }
  }

  String? _orNull(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save() async {
    FocusScope.of(context).unfocus();

    final name = _nameCtrl.text.trim();
    final spec = _specializationCtrl.text.trim();
    final quals = _qualificationsCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();

    int? years;
    final yearsText = _yearsCtrl.text.trim();
    if (yearsText.isNotEmpty) {
      years = int.tryParse(yearsText);
      if (years == null || years < 0 || years > 60) {
        _snack('Years of experience must be a number from 0 to 60');
        return;
      }
    }
    if (name.isEmpty) {
      _snack('Please enter your full name');
      return;
    }
    if (_listed && (spec.isEmpty || quals.isEmpty)) {
      _snack(
          'Add your specialization and qualifications to appear in the parent directory');
      return;
    }
    if (_showPhone && phone.isEmpty) {
      _snack('Enter a phone number, or turn off "Show my phone number"');
      return;
    }

    setState(() => _saving = true);
    try {
      await MessagingService.saveMyTeacherProfile(MyTeacherProfile(
        fullName: name,
        school: _orNull(_schoolCtrl.text),
        qualifications: _orNull(quals),
        specialization: _orNull(spec),
        bio: _orNull(_bioCtrl.text),
        phone: _orNull(phone),
        yearsExperience: years,
        showEmail: _showEmail,
        showPhone: _showPhone,
        isListed: _listed,
        acceptingRequests: _accepting,
      ));
      ParentProfileService.displayName.value = name;
      if (!mounted) return;
      _snack('Profile saved');
      Navigator.pop(context);
    } catch (e) {
      _snack('Could not save: ${_msg(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF0F4F8)),
      body: Column(
        children: [
          _buildHeader(context),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _loadError != null
                ? _buildError()
                : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
              keyboardDismissBehavior:
              ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                children: [
                  _buildPhotoCard(),
                  const SizedBox(height: 16),
                  _buildPersonalCard(),
                  const SizedBox(height: 16),
                  _buildProfessionalCard(),
                  const SizedBox(height: 16),
                  _buildContactCard(),
                  const SizedBox(height: 16),
                  _buildDirectoryCard(),
                  const SizedBox(height: 24),
                  _buildActionButtons(context),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 40, color: ThemedColors.fg(Color(0xFFEF4444))),
                  const SizedBox(height: 12),
                  Text(_loadError ?? 'Something went wrong',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ThemedColors.fg(Color(0xFF6B7280)))),
                  const SizedBox(height: 16),
                  ElevatedButton(onPressed: _load, child: const Text('Try again')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- Header (purple gradient + white text: intentionally not themed) ---
  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6), Color(0xFFEC4899)],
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
            'This is what parents see when they look for a teacher',
            style: TextStyle(fontSize: 13, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  // ─── Cards ────────────────────────────────────────────────
  Future<void> _pickImage(ImageSource source) async {
    Navigator.pop(context); // close the sheet
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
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
      _snack('Could not upload photo');
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Upload from gallery'),
              onTap: () => _pickImage(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () => _pickImage(ImageSource.camera),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoCard() {
    final hasPhoto = _pickedPhotoBytes != null || _avatarUrl != null;
    return _card(
      title: 'Profile Photo',
      children: [
        Row(
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ThemedColors.bg(const Color(0xFFE2E8F0)),
                border: Border.all(color: const Color(0xFF6366F1), width: 3),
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
                          size: 44, color: ThemedColors.fg(const Color(0xFF94A3B8))),
                    if (_uploadingPhoto)
                      Container(
                        color: Colors.black38,
                        child: const Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                                strokeWidth: 3, color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ElevatedButton.icon(
                    onPressed: _uploadingPhoto ? null : _showPhotoOptions,
                    icon: const Icon(Icons.camera_alt, size: 18),
                    label: Text(hasPhoto ? 'Change Photo' : 'Add Photo'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Parents see this photo in the teacher directory and in chats.',
                    style: TextStyle(
                        fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
  Widget _buildPersonalCard() {
    return _card(
      title: 'Personal Information',
      children: [
        _field('Full Name', _nameCtrl, hint: 'e.g. Ms. Sarah Khan'),
        const SizedBox(height: 16),
        _field('Email Address', TextEditingController(text: _email),
            readOnly: true,
            helper: 'Your sign-in email. Change it in Settings.'),
      ],
    );
  }

  Widget _buildProfessionalCard() {
    return _card(
      title: 'Professional Information',
      children: [
        _field('School Name', _schoolCtrl),
        const SizedBox(height: 16),
        _field('Specialization', _specializationCtrl,
            hint: 'e.g. Reading Specialist, Special Education'),
        const SizedBox(height: 16),
        _field('Qualifications', _qualificationsCtrl,
            hint: 'e.g. M.Ed Special Education, Orton-Gillingham certified',
            maxLines: 3,
            maxLength: 300),
        const SizedBox(height: 16),
        _field('Years of Experience', _yearsCtrl,
            keyboardType: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 2),
        const SizedBox(height: 16),
        _field('About You', _bioCtrl,
            hint: 'A short introduction for parents',
            maxLines: 4,
            maxLength: 600),
      ],
    );
  }

  Widget _buildContactCard() {
    return _card(
      title: 'Contact Details',
      children: [
        _field('Phone Number', _phoneCtrl,
            keyboardType: TextInputType.phone, maxLength: 20),
        const SizedBox(height: 8),
        _switchRow(
          'Show my email to parents',
          'Parents will see $_email',
          _showEmail,
              (v) => setState(() => _showEmail = v),
        ),
        _switchRow(
          'Show my phone number to parents',
          'Only shown if you enter a number above',
          _showPhone,
              (v) => setState(() => _showPhone = v),
        ),
      ],
    );
  }

  Widget _buildDirectoryCard() {
    return _card(
      title: 'Parent Directory',
      children: [
        _switchRow(
          'List me in the parent directory',
          'Parents can find you and send a request to connect',
          _listed,
              (v) => setState(() => _listed = v),
        ),
        _switchRow(
          'Accepting new requests',
          'Turn off to pause new requests without leaving the directory',
          _accepting,
              (v) => setState(() => _accepting = v),
        ),
      ],
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _saving ? null : _save,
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
                child: _saving
                    ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                    : Text('Save Changes',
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

  // --- Helpers ---
  Widget _card({required String title, required List<Widget> children}) {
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(Color(0xFF333333)))),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  Widget _switchRow(
      String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
      title: Text(title,
          style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: ThemedColors.fg(Color(0xFF333333)))),
      subtitle: Text(subtitle,
          style: TextStyle(fontSize: 13, color: ThemedColors.fg(Color(0xFF6B7280)))),
    );
  }

  Widget _field(
      String label,
      TextEditingController ctrl, {
        String? hint,
        String? helper,
        TextInputType? keyboardType,
        List<TextInputFormatter>? formatters,
        int maxLines = 1,
        int? maxLength,
        bool readOnly = false,
      }) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: 2),
    );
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
          readOnly: readOnly,
          keyboardType: keyboardType,
          inputFormatters: formatters,
          maxLines: maxLines,
          maxLength: maxLength,
          style: TextStyle(
              fontSize: 16,
              color: ThemedColors.fg(
                  readOnly ? const Color(0xFF6B7280) : const Color(0xFF333333))),
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            hintStyle: TextStyle(color: ThemedColors.fg(Color(0xFF9CA3AF))),
            contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: border(ThemedColors.line(const Color(0xFFE2E8F0))),
            enabledBorder: border(ThemedColors.line(const Color(0xFFE2E8F0))),
            focusedBorder: border(ThemedColors.line(const Color(0xFF6366F1))),
            filled: true,
            fillColor: ThemedColors.bg(
                readOnly ? const Color(0xFFF3F4F6) : Colors.white),
          ),
        ),
      ],
    );
  }
}