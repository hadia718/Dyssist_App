import 'package:flutter/material.dart';

class TextReaderScreen extends StatefulWidget {
  const TextReaderScreen({super.key});

  @override
  State<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends State<TextReaderScreen> {
  bool _hasImage = false;
  String _extractedText = '';
  bool _isReading = false;

  void _handleCapture() {
    setState(() {
      _hasImage = true;
      _extractedText =
      'Once upon a time, in a magical forest, there lived a friendly dragon who loved to read books.';
    });
  }

  void _handleUpload() {
    setState(() {
      _hasImage = true;
      _extractedText =
      'The quick brown fox jumps over the lazy dog. Reading is fun and helps us learn new things every day!';
    });
  }

  void _handleRead() {
    setState(() => _isReading = true);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isReading = false);
    });
  }

  void _handleReset() {
    setState(() {
      _hasImage = false;
      _extractedText = '';
      _isReading = false;
    });
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding:
                const EdgeInsets.fromLTRB(16, 24, 16, 40),
                child: _hasImage
                    ? _buildPreviewState()
                    : _buildEmptyState(),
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
  Widget _buildHeader() {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
            bottom: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back,
                color: Color(0xFF6366F1), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          const Text('Text Reader 📖',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333))),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // EMPTY STATE
  // ─────────────────────────────────────────
  Widget _buildEmptyState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
            'Take a picture or upload text to read aloud.',
            style: TextStyle(
                fontSize: 16,
                color: Color(0xFF6B7280),
                height: 1.6)),
        const SizedBox(height: 24),
        _optionCard(
          title: 'Take a Picture 📷',
          subtitle: 'Capture text from a book or page',
          icon: Icons.camera_alt_outlined,
          iconBg: const Color(0xFFEEF2FF),
          iconColor: const Color(0xFF6366F1),
          border: const Color(0xFFEEF2FF),
          onTap: _handleCapture,
        ),
        const SizedBox(height: 16),
        _optionCard(
          title: 'Upload from Device 📁',
          subtitle: 'Choose from files or gallery',
          icon: Icons.upload_outlined,
          iconBg: const Color(0xFFD1FAE5),
          iconColor: const Color(0xFF10B981),
          border: const Color(0xFFD1FAE5),
          onTap: _handleUpload,
        ),
      ],
    );
  }

  Widget _optionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required Color border,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border, width: 2),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 12,
                offset: const Offset(0, 4))
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: iconColor, size: 32),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333))),
            const SizedBox(height: 8),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6B7280),
                    height: 1.6)),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // PREVIEW STATE
  // ─────────────────────────────────────────
  Widget _buildPreviewState() {
    return Column(
      children: [
        // Image placeholder
        Container(
          width: double.infinity,
          height: 180,
          decoration: BoxDecoration(
            color: const Color(0xFFE5E7EB),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          child: const Center(
            child: Icon(Icons.image_outlined,
                color: Color(0xFF9CA3AF), size: 64),
          ),
        ),
        const SizedBox(height: 16),
        // Extracted text
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Extracted Text:',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333))),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_extractedText,
                    style: const TextStyle(
                        fontSize: 16,
                        color: Color(0xFF333333),
                        height: 1.8)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Read button
        GestureDetector(
          onTap: _isReading ? null : _handleRead,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: _isReading
                  ? const Color(0xFF9CA3AF)
                  : const Color(0xFF6366F1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _isReading
                      ? Icons.volume_up
                      : Icons.play_arrow,
                  color: Colors.white,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  _isReading ? 'Reading...' : 'Read Text',
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Try again button
        GestureDetector(
          onTap: _handleReset,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Center(
              child: Text('Try Again',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280))),
            ),
          ),
        ),
      ],
    );
  }
}