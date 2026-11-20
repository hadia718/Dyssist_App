import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/document_text_service.dart';
import '../../services/tts_service.dart';
import '../../services/text_reader_pdf_service.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';
import '../../providers/accessibility_provider.dart';

import '../../theme/themed_colors.dart';
class TextReaderScreen extends StatefulWidget {
  const TextReaderScreen({super.key});

  @override
  State<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends State<TextReaderScreen> {
  bool _hasImage = false;
  /// The photo's bytes, so the preview works on every platform (web has no
  /// dart:io File).
  Uint8List? _imageBytes;
  /// Name of the uploaded file, shown when it isn't a photo.
  String? _fileName;
  String _extractedText = '';
  bool _isLoading = false;
  bool _isReading = false;
  String? _errorMessage;
  bool _isPdfGenerating = false;
  // Toolbox: not affected by the child's Audio Settings.
  final _tts = TtsService(useChildSettings: false);

  // Local font state strictly for the extracted text box
  String _extractedTextFont = AccessibilityProvider.instance.active.fontFamily;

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
      final saved = await TextReaderPdfService.downloadAsPdf(
        text: _extractedText,
        fontFamily: _extractedTextFont,
        fontBytes: fontBytes,
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved)));
      }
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
  /// image_picker can only open a camera on phones and in the browser; on
  /// Windows/macOS/Linux it throws, so the camera option is refused there.
  static bool get _cameraSupported =>
      kIsWeb || Platform.isAndroid || Platform.isIOS;

  Future<void> _handleCapture() async {
    setState(() => _errorMessage = null);

    if (!_cameraSupported) {
      setState(() => _errorMessage =
          "There's no camera here. Use \"Upload from Device\" instead.");
      return;
    }

    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.camera,
        // Full-size camera photos are several MB; this keeps uploads quick
        // while staying sharp enough to read.
        imageQuality: 85,
        maxWidth: 2000,
        maxHeight: 2000,
      );
      if (picked == null) return;

      await _processFile(
        // Camera photos can have an empty or extension-less name.
        name: picked.name.contains('.') ? picked.name : 'photo.jpg',
        bytes: await picked.readAsBytes(),
        path: kIsWeb ? null : picked.path,
      );
    } on PlatformException catch (e) {
      debugPrint('[TextReader] camera failed: ${e.code} ${e.message}');
      if (mounted) {
        setState(() => _errorMessage = e.code.contains('access_denied')
            ? 'Camera access is turned off. Allow it in your phone settings and try again.'
            : 'Could not open the camera. Please try again.');
      }
    } catch (e) {
      debugPrint('[TextReader] camera failed: $e');
      if (mounted) {
        setState(() => _errorMessage = 'Could not open the camera. Please try again.');
      }
    }
  }

  /// Any readable file: photos, PDFs, Word/PowerPoint/OpenDocument files,
  /// EPUB books and plain text — see DocumentTextService.
  Future<void> _handleUpload() async {
    setState(() => _errorMessage = null);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: DocumentTextService.pickerType,
        allowedExtensions: DocumentTextService.pickerExtensions,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() => _errorMessage = 'That file looks empty — try another one. 📄');
        return;
      }
      await _processFile(
        name: file.name,
        bytes: bytes,
        path: kIsWeb ? null : file.path,
      );
    } catch (e) {
      debugPrint('[TextReader] could not pick file: $e');
      if (mounted) {
        setState(() => _errorMessage = 'Could not open that file. Please try again.');
      }
    }
  }

  /// Shows the file (a preview for photos, its name otherwise) and reads the
  /// text out of it.
  Future<void> _processFile({
    required String name,
    required Uint8List bytes,
    String? path,
  }) async {
    setState(() {
      _isLoading = true;
      _hasImage = true;
      _fileName = name;
      _imageBytes = DocumentTextService.isImage(name, bytes) ? bytes : null;
      _extractedText = '';
    });

    try {
      final text = await DocumentTextService.extract(
        name: name,
        bytes: bytes,
        path: path,
      );
      if (mounted) {
        setState(() {
          _extractedText = text;
          _isLoading = false;
        });
      }
    } on DocumentReadException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.message;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[TextReader] could not read file: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not read that file. Please try again.';
          _isLoading = false;
        });
      }
    }
  }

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
      _imageBytes = null;
      _fileName = null;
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
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('Text Reader 📖',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFF333333)))),
            ),
          ),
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
        Text('Take a picture or upload a file (PDF, Word, text, photo…) to read aloud.',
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
          subtitle: 'PDF, Word, PowerPoint, text, e-books or photos',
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
            child: _imageBytes != null
                ? Image.memory(_imageBytes!, fit: BoxFit.cover)
                // A document: show its name instead of a picture.
                : Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.description_outlined,
                        color: ThemedColors.fg(const Color(0xFF6366F1)), size: 56),
                    if (_fileName != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _fileName!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF333333))),
                      ),
                    ],
                  ],
                ),
              ),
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
                Flexible(
                  child: Text(
                    _isReading ? 'Stop Reading' : 'Read Text',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(Colors.white)),
                  ),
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
                Flexible(
                  child: Text(
                    _isPdfGenerating ? 'Generating PDF...' : 'Download as PDF',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.fg(Colors.white),
                    ),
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