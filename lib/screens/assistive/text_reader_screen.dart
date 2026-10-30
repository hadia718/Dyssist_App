import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/ocr_service.dart';
import '../../services/tts_service.dart';
import '../../services/text_reader_pdf_service.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

import '../../theme/themed_colors.dart';
class TextReaderScreen extends StatefulWidget {
  const TextReaderScreen({super.key});

  @override
  State<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends State<TextReaderScreen> {
  bool _hasImage = false;
  File? _imageFile;
  String _extractedText = '';
  bool _isLoading = false;
  bool _isReading = false;
  String? _errorMessage;
  bool _isPdfGenerating = false;
  final _tts = TtsService();

  // Local font state strictly for the extracted text box
  String _extractedTextFont = 'OpenDyslexic';

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    context.read<CompanionController>().updateScreenContext({
      'screen': 'text_reader',
    });
    _tts.onComplete = () {
      if (mounted) setState(() => _isReading = false);
    };
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  void _showLocalFontSelector() {
    const fonts = {
      'Nunito': 'Nunito (Standard)',
      'OpenDyslexic': 'OpenDyslexic Regular',
      'OpenDyslexic3': 'OpenDyslexic3 Bold',
      'OpenDyslexicAlta': 'OpenDyslexic Alta',
    };

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFE5E7EB)),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Change Extracted Text Font 🔤',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: ThemedColors.fg(const Color(0xFF333333)),
              ),
            ),
            const SizedBox(height: 16),
            ...fonts.entries.map((entry) {
              final isSelected = _extractedTextFont == entry.key;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  entry.value,
                  style: TextStyle(
                    fontFamily: entry.key,
                    fontSize: 16,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? ThemedColors.fg(const Color(0xFF6366F1))
                        : ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
                trailing: isSelected
                    ? Icon(Icons.check_circle, color: ThemedColors.fg(const Color(0xFF6366F1)))
                    : null,
                onTap: () {
                  setState(() => _extractedTextFont = entry.key);
                  Navigator.pop(context);
                },
              );
            }),
          ],
        ),
      ),
    );
  }
  Future<void> _handleDownloadPdf() async {
    if (_extractedText.isEmpty || _isPdfGenerating) return;

    setState(() => _isPdfGenerating = true);

    try {
      String assetPath;
      switch (_extractedTextFont) {
        case 'Nunito':
          assetPath = 'assets/fonts/Nunito-VariableFont_wght.ttf';
          break;
        case 'OpenDyslexic3':
          assetPath = 'assets/fonts/OpenDyslexic3-Bold.ttf';
          break;
        case 'OpenDyslexicAlta':
          assetPath = 'assets/fonts/OpenDyslexicAlta-Bold.ttf';
          break;
        case 'OpenDyslexic':
        default:
          assetPath = 'assets/fonts/OpenDyslexic-Regular.ttf';
          break;
      }

      final fontBytes = await TextReaderPdfService.loadFontBytes(assetPath);
      await TextReaderPdfService.downloadAsPdf(
        text: _extractedText,
        fontFamily: _extractedTextFont,
        fontBytes: fontBytes,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Could not create PDF, please try again.'),
            backgroundColor: ThemedColors.bg(Colors.redAccent),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPdfGenerating = false);
      }
    }
  }
  Future<void> _pickAndProcessImage(ImageSource source) async {
    setState(() {
      _errorMessage = null;
    });

    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 90,
      );

      if (pickedFile == null) return;

      final file = File(pickedFile.path);

      setState(() {
        _isLoading = true;
        _imageFile = file;
        _hasImage = true;
      });

      final text = await OcrService.instance.extractTextFromImage(file);

      if (mounted) {
        setState(() {
          _extractedText = text.isEmpty
              ? 'No text found in the image. Please try a clearer photo.'
              : text;
          _isLoading = false;
        });
      }
    } on OcrUnsupportedException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.message;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not read that image. Please try again.';
          _isLoading = false;
        });
      }
    }
  }

  void _handleCapture() => _pickAndProcessImage(ImageSource.camera);

  void _handleUpload() => _pickAndProcessImage(ImageSource.gallery);

  void _handleRead() async {
    if (_extractedText.isEmpty) return;

    if (_isReading) {
      await _tts.stop();
      if (mounted) setState(() => _isReading = false);
    } else {
      setState(() => _isReading = true);
      await _tts.speak(_extractedText);
    }
  }

  void _handleReset() {
    _tts.stop();
    setState(() {
      _hasImage = false;
      _imageFile = null;
      _extractedText = '';
      _isReading = false;
      _isLoading = false;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8F9FC)),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
                child: Column(
                  children: [
                    if (_errorMessage != null) ...[
                      _buildErrorBanner(_errorMessage!),
                      const SizedBox(height: 16),
                    ],
                    _hasImage ? _buildPreviewState() : _buildEmptyState(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back,
                color: ThemedColors.fg(const Color(0xFF6366F1)), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Text('Text Reader 📖',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const Spacer(),
          IconButton(
            icon: Icon(Icons.font_download_outlined,
                color: ThemedColors.fg(const Color(0xFF6366F1)), size: 24),
            tooltip: 'Change Extracted Text Font',
            onPressed: _showLocalFontSelector,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFEE2E2)),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThemedColors.line(const Color(0xFFFCA5A5)), width: 1.5),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: ThemedColors.fg(const Color(0xFFDC2626)), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: ThemedColors.fg(const Color(0xFF991B1B)),
                  height: 1.5),
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF991B1B)), size: 18),
            onPressed: () => setState(() => _errorMessage = null),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Take a picture or upload text to read aloud.',
            style: TextStyle(
                fontSize: 16, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.6)),
        const SizedBox(height: 24),
        _optionCard(
          title: 'Take a Picture 📷',
          subtitle: 'Capture text from a book or page',
          icon: Icons.camera_alt_outlined,
          iconBg: ThemedColors.bg(const Color(0xFFEEF2FF)),
          iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
          border: ThemedColors.bg(const Color(0xFFEEF2FF)),
          onTap: _handleCapture,
        ),
        const SizedBox(height: 16),
        _optionCard(
          title: 'Upload from Device 📁',
          subtitle: 'Choose from files or gallery',
          icon: Icons.upload_outlined,
          iconBg: ThemedColors.bg(const Color(0xFFD1FAE5)),
          iconColor: ThemedColors.bg(const Color(0xFF10B981)),
          border: ThemedColors.bg(const Color(0xFFD1FAE5)),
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
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border, width: 2),
          boxShadow: [
            BoxShadow(
                color: ThemedColors.bg(Colors.black).withOpacity(0.08),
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
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF333333)))),
            const SizedBox(height: 8),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)), height: 1.6)),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewState() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          height: 180,
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFE5E7EB)),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: ThemedColors.bg(Colors.black).withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: _imageFile != null
                ? (kIsWeb
                ? Image.network(_imageFile!.path, fit: BoxFit.cover)
                : Image.file(_imageFile!, fit: BoxFit.cover))
                : Center(
              child: Icon(Icons.image_outlined,
                  color: ThemedColors.fg(const Color(0xFF9CA3AF)), size: 64),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: ThemedColors.bg(Colors.black).withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Extracted Text:',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFF8F9FC)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _isLoading
                    ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: CircularProgressIndicator(
                        color: ThemedColors.bg(const Color(0xFF6366F1))),
                  ),
                )
                    : Text(
                  _extractedText,
                  style: TextStyle(
                    fontFamily: _extractedTextFont, // Applies ONLY here!
                    fontSize: 16,
                    color: ThemedColors.fg(const Color(0xFF333333)),
                    height: 1.8,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: _isLoading ? null : _handleRead,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: _isReading
                  ? ThemedColors.bg(const Color(0xFFEF4444))
                  : (_isLoading
                  ? ThemedColors.fg(const Color(0xFF9CA3AF))
                  : ThemedColors.bg(const Color(0xFF6366F1))),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _isReading ? Icons.stop : Icons.play_arrow,
                  color: ThemedColors.fg(Colors.white),
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  _isReading ? 'Stop Reading' : 'Read Text',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(Colors.white)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: (_extractedText.isNotEmpty && !_isPdfGenerating) ? _handleDownloadPdf : null,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: (_extractedText.isNotEmpty && !_isPdfGenerating)
                  ? ThemedColors.bg(const Color(0xFF10B981))
                  : ThemedColors.fg(const Color(0xFF9CA3AF)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isPdfGenerating)
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: ThemedColors.bg(Colors.white),
                      strokeWidth: 2,
                    ),
                  )
                else
                  Icon(
                    Icons.picture_as_pdf_outlined,
                    color: ThemedColors.fg(Colors.white),
                    size: 22,
                  ),
                const SizedBox(width: 8),
                Text(
                  _isPdfGenerating ? 'Generating PDF...' : 'Download as PDF',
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
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _handleReset,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFF3F4F6)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: Text('Try Again',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ),
          ),
        ),
      ],
    );
  }
}