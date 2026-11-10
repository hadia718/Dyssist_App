import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/writing_helper_api_service.dart';
import '../../theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

import '../../theme/themed_colors.dart';
enum _InputSource { type, photo, draw }

class WritingHelperScreen extends StatefulWidget {
  const WritingHelperScreen({super.key});

  @override
  State<WritingHelperScreen> createState() => _WritingHelperScreenState();
}

class _WritingHelperScreenState extends State<WritingHelperScreen> {
  final _controller = TextEditingController();
  final _picker = ImagePicker();
  final _canvasKey = GlobalKey();

  Uint8List? _pickedImageBytes;
  String? _pickedImageName;
  String _mode = 'strict'; // 'strict' | 'flow'
  _InputSource _source = _InputSource.type;

  // Each input source keeps its own result/error/loading state, so
  // switching tabs never shows another tab's in-flight check or result.
  final Map<_InputSource, bool> _isCheckingBySource = {
    for (final s in _InputSource.values) s: false,
  };
  final Map<_InputSource, WritingHelperResult?> _resultBySource = {
    for (final s in _InputSource.values) s: null,
  };
  final Map<_InputSource, String?> _errorBySource = {
    for (final s in _InputSource.values) s: null,
  };

  final List<List<Offset>> _strokes = [];
  bool _isDrawing = false;

  @override
  void initState() {
    super.initState();
    context.read<CompanionController>().updateScreenContext({
      'screen': 'writing_helper',
      'inputSource': 'type',
      'correctionMode': _mode,
      'description': 'Child is on the Writing Helper, about to type, '
          'upload a photo of, or draw some writing to get checked.',
    });
  }
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────
  // ACTIONS
  // ─────────────────────────────────────────

  void _switchSource(_InputSource source) {
    setState(() {
      _source = source;
    });
    context.read<CompanionController>().updateScreenContext({
      'screen': 'writing_helper',
      'inputSource': source.name,
      'correctionMode': _mode,
      'description': switch (source) {
        _InputSource.type => 'Child switched to typing their writing.',
        _InputSource.photo => 'Child switched to uploading a photo of '
            'their writing.',
        _InputSource.draw => 'Child switched to drawing their writing '
            'by hand.',
      },
    });
  }

  Future<void> _showUploadOptions() async {
    final imgSource = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: ThemedColors.bg(Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 48,
              height: 6,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.camera_alt_outlined, color: ThemedColors.fg(const Color(0xFF10B981))),
              title: const Text('Take a Photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: ThemedColors.fg(const Color(0xFF10B981))),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (imgSource == null) return;

    final picked = await _picker.pickImage(
      source: imgSource,
      imageQuality: 85,
      maxWidth: 2000,
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();

    setState(() {
      _pickedImageBytes = bytes;
      _pickedImageName = picked.name;
      _resultBySource[_InputSource.photo] = null;
      _errorBySource[_InputSource.photo] = null;
    });

    _handleCheck();
  }

  void _clearImage() {
    setState(() {
      _pickedImageBytes = null;
      _pickedImageName = null;
      _resultBySource[_InputSource.photo] = null;
      _errorBySource[_InputSource.photo] = null;
    });
  }

  void _clearCanvas() {
    setState(() {
      _strokes.clear();
      _resultBySource[_InputSource.draw] = null;
      _errorBySource[_InputSource.draw] = null;
    });
  }

  /// Renders whatever is on the drawing canvas out to a PNG in memory.
  /// The canvas has an opaque white background baked into the same
  /// RepaintBoundary, so the exported image looks like a normal photo of
  /// writing -- no transparency for the OCR step to trip over.
  Future<Uint8List?> _captureCanvas() async {
    try {
      final boundary =
      _canvasKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleCheck() async {
    final source = _source; // captured now, so a late response always
    // updates the right tab even if the user
    // has switched to a different one by then
    if (_isCheckingBySource[source] == true) return;

    Uint8List? imageBytes;
    String? imageFilename;
    String? typedText;

    switch (source) {
      case _InputSource.type:
        typedText = _controller.text.trim();
        if (typedText.isEmpty) return;
        break;
      case _InputSource.photo:
        if (_pickedImageBytes == null) return;
        imageBytes = _pickedImageBytes;
        imageFilename = _pickedImageName;
        break;
      case _InputSource.draw:
        if (_strokes.isEmpty) return;
        imageBytes = await _captureCanvas();
        imageFilename = 'drawing.png';
        if (imageBytes == null) {
          setState(() => _errorBySource[source] = "Couldn't read the drawing. Try again!");
          return;
        }
        break;
    }

    setState(() {
      _isCheckingBySource[source] = true;
      _errorBySource[source] = null;
      _resultBySource[source] = null;
    });

    try {
      final result = await WritingHelperApiService.check(
        text: imageBytes == null ? typedText : null,
        imageBytes: imageBytes,
        imageFilename: imageFilename,
        mode: _mode,
      );
      if (!mounted) return;
      setState(() {
        _resultBySource[source] = result;
        _isCheckingBySource[source] = false;
      });
      context.read<CompanionController>().updateScreenContext({
        'screen': 'writing_helper',
        'inputSource': source.name,
        'correctionMode': _mode,
        'hasChanges': result.hasChanges,
        'description': result.hasChanges
            ? 'Child just checked their writing and got some suggested '
            'corrections.'
            : 'Child just checked their writing and it came back clean, '
            'no corrections needed.',
      });
      if (result.hasChanges) {
        context.read<CompanionController>().reportWrongAnswer();
      } else {
        context.read<CompanionController>().reportCorrectAnswer();
      }
    } on WritingHelperApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorBySource[source] = e.friendlyMessage;
        _isCheckingBySource[source] = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorBySource[source] = "Something went wrong. Try again!";
        _isCheckingBySource[source] = false;
      });
    }
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isChecking = _isCheckingBySource[_source] ?? false;
    final result = _resultBySource[_source];
    final error = _errorBySource[_source];

    final canCheck = !isChecking &&
        switch (_source) {
          _InputSource.type => _controller.text.trim().isNotEmpty,
          _InputSource.photo => _pickedImageBytes != null,
          _InputSource.draw => _strokes.isNotEmpty,
        };

    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8F9FC)),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                physics: _isDrawing
                    ? const NeverScrollableScrollPhysics()
                    : const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Type, upload, or draw your writing to get help.',
                        style: AppTextStyles.bodySmall),
                    const SizedBox(height: 24),
                    _buildModeToggle(),
                    const SizedBox(height: 20),
                    _buildSourceTabs(),
                    const SizedBox(height: 20),
                    _buildSourceContent(),
                    const SizedBox(height: 24),
                    _buildCheckButton(canCheck, isChecking),
                    if (error != null) ...[
                      const SizedBox(height: 20),
                      _buildError(error),
                    ],
                    if (result != null) ...[
                      const SizedBox(height: 24),
                      if (result.hasChanges) ...[
                        _buildSuggestions(result),
                        const SizedBox(height: 16),
                      ],
                      _buildCorrectedText(result),
                    ],
                  ],
                ),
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
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: ThemedColors.fg(const Color(0xFF10B981)), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          const Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('Writing Helper ✍️',
                  style: AppTextStyles.h3),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // CORRECTION-MODE TOGGLE (strict vs flow)
  // ─────────────────────────────────────────
  Widget _buildModeToggle() {
    Widget chip(String label, String value) {
      final selected = _mode == value;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            setState(() => _mode = value);
            context.read<CompanionController>().updateScreenContext({
              'screen': 'writing_helper',
              'inputSource': _source.name,
              'correctionMode': value,
              'description': 'Child switched Writing Helper to '
                  '"$value" correction mode.',
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected ? ThemedColors.bg(const Color(0xFF10B981)) : ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? ThemedColors.line(const Color(0xFF10B981)) : ThemedColors.line(const Color(0xFFE5E7EB)),
                width: 2,
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                fontSize: 14,
                color: selected ? ThemedColors.bg(Colors.white) : ThemedColors.fg(const Color(0xFF6B7280)),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('Spelling Only', 'strict'),
        const SizedBox(width: 12),
        chip('Spelling & Flow', 'flow'),
      ],
    );
  }

  // ─────────────────────────────────────────
  // INPUT-SOURCE TABS (type / photo / draw)
  // ─────────────────────────────────────────
  Widget _buildSourceTabs() {
    Widget tab(String label, IconData icon, _InputSource source) {
      final selected = _source == source;
      return Expanded(
        child: GestureDetector(
          onTap: () => _switchSource(source),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? ThemedColors.bg(const Color(0xFFD1FAE5)) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Icon(icon,
                    size: 20,
                    color: selected ? ThemedColors.fg(const Color(0xFF10B981)) : ThemedColors.fg(const Color(0xFF9CA3AF))),
                const SizedBox(height: 4),
                Text(label,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 12,
                      color: selected ? ThemedColors.bg(const Color(0xFF10B981)) : ThemedColors.fg(const Color(0xFF9CA3AF)),
                    )),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
      ),
      child: Row(
        children: [
          tab('Type', Icons.keyboard_outlined, _InputSource.type),
          tab('Upload Photo', Icons.upload_outlined, _InputSource.photo),
          tab('Draw', Icons.gesture, _InputSource.draw),
        ],
      ),
    );
  }

  Widget _buildSourceContent() {
    switch (_source) {
      case _InputSource.type:
        return _buildTextInput();
      case _InputSource.photo:
        return _pickedImageBytes != null ? _buildImagePreview() : _buildUploadButton();
      case _InputSource.draw:
        return _buildDrawingArea();
    }
  }

  // ─────────────────────────────────────────
  // UPLOAD BUTTON
  // ─────────────────────────────────────────
  Widget _buildUploadButton() {
    return GestureDetector(
      onTap: _showUploadOptions,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: ThemedColors.line(const Color(0xFFD1FAE5)), width: 2),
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
                color: ThemedColors.bg(const Color(0xFFD1FAE5)),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(Icons.upload_outlined, color: ThemedColors.fg(const Color(0xFF10B981)), size: 32),
            ),
            const SizedBox(height: 16),
            const Text('Upload Image or File 📁',
                textAlign: TextAlign.center,
                style: AppTextStyles.h4),
            const SizedBox(height: 8),
            const Text('Upload handwritten or typed work',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySmall),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // IMAGE PREVIEW
  // ─────────────────────────────────────────
  Widget _buildImagePreview() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThemedColors.line(const Color(0xFFD1FAE5)), width: 2),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(_pickedImageBytes!,
                height: 220, fit: BoxFit.cover, width: double.infinity),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: (_isCheckingBySource[_InputSource.photo] ?? false) ? null : _clearImage,
            icon: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFFEF4444)), size: 18),
            label: Text('Remove photo',
                style: AppTextStyles.caption.copyWith(color: ThemedColors.bg(const Color(0xFFEF4444)))),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // DRAWING AREA (finger / stylus input)
  // ─────────────────────────────────────────
  Widget _buildDrawingArea() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Write with your finger or a stylus:',
            style: AppTextStyles.label),
        const SizedBox(height: 8),
        Listener(
          onPointerDown: (event) {
            setState(() {
              _isDrawing = true;
              _strokes.add([event.localPosition]);
              _resultBySource[_InputSource.draw] = null;
              _errorBySource[_InputSource.draw] = null;
            });
          },
          onPointerMove: (event) {
            setState(() {
              _strokes.last.add(event.localPosition);
            });
          },
          onPointerUp: (_) => setState(() => _isDrawing = false),
          onPointerCancel: (_) => setState(() => _isDrawing = false),
          child: RepaintBoundary(
            key: _canvasKey,
            child: Container(
              height: 260,
              width: double.infinity,
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: ThemedColors.line(const Color(0xFFD1FAE5)), width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: CustomPaint(
                  painter: _WritingCanvasPainter(_strokes),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_strokes.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: (_isCheckingBySource[_InputSource.draw] ?? false) ? null : _clearCanvas,
              icon: Icon(Icons.refresh, color: ThemedColors.fg(const Color(0xFFEF4444)), size: 18),
              label: Text('Clear',
                  style: AppTextStyles.caption.copyWith(color: ThemedColors.bg(const Color(0xFFEF4444)))),
            ),
          ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // TEXT INPUT
  // ─────────────────────────────────────────
  Widget _buildTextInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Type Your Writing:',
            style: AppTextStyles.label),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          maxLines: 8,
          onChanged: (_) => setState(() {}),
          style: AppTextStyles.body.copyWith(fontSize: 16),
          decoration: InputDecoration(
            hintText: 'Start writing here...',
            hintStyle: AppTextStyles.bodySmall,
            contentPadding: const EdgeInsets.all(16),
            filled: true,
            fillColor: ThemedColors.bg(Colors.white),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(color: ThemedColors.line(const Color(0xFF10B981)), width: 2),
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // CHECK BUTTON
  // ─────────────────────────────────────────
  Widget _buildCheckButton(bool enabled, bool isChecking) {
    return GestureDetector(
      onTap: enabled ? _handleCheck : null,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: enabled ? ThemedColors.bg(const Color(0xFF10B981)) : ThemedColors.fg(const Color(0xFF9CA3AF)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isChecking)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: ThemedColors.bg(Colors.white), strokeWidth: 2),
              )
            else
              Icon(Icons.check_circle_outline, color: ThemedColors.fg(Colors.white), size: 22),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                isChecking ? 'Checking...' : 'Check Writing',
                style: AppTextStyles.button.copyWith(fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // ERROR
  // ─────────────────────────────────────────
  Widget _buildError(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFEE2E2)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFFCA5A5)), width: 2),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: ThemedColors.fg(const Color(0xFFEF4444)), size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message,
                style: AppTextStyles.bodySmall.copyWith(color: ThemedColors.bg(const Color(0xFF991B1B)))),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // SUGGESTIONS
  // ─────────────────────────────────────────
  Widget _buildSuggestions(WritingHelperResult result) {
    final changes = result.changes;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFEF3C7)),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThemedColors.line(const Color(0xFFFCD34D)), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, color: ThemedColors.fg(const Color(0xFFF59E0B)), size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    'Found ${changes.length} suggestion${changes.length > 1 ? 's' : ''}:',
                    style: AppTextStyles.h4.copyWith(fontSize: 16)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final c in changes)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: TextSpan(
                      style: AppTextStyles.body.copyWith(fontSize: 15),
                      children: [
                        const TextSpan(text: '"'),
                        TextSpan(
                            text: c.original,
                            style: TextStyle(
                                color: ThemedColors.fg(const Color(0xFFEF4444)), fontWeight: FontWeight.w700)),
                        const TextSpan(text: '" → "'),
                        TextSpan(
                            text: c.corrected,
                            style: TextStyle(
                                color: ThemedColors.fg(const Color(0xFF10B981)), fontWeight: FontWeight.w700)),
                        const TextSpan(text: '"'),
                      ],
                    ),
                  ),
                  if (c.explanation.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(c.explanation, style: AppTextStyles.caption),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // CORRECTED TEXT (with corrections highlighted inline)
  // ─────────────────────────────────────────
  Widget _buildCorrectedText(WritingHelperResult result) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThemedColors.line(const Color(0xFFD1FAE5)), width: 2),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withOpacity(0.08), blurRadius: 12, offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle, color: ThemedColors.fg(const Color(0xFF10B981)), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Corrected Text:',
                    style: AppTextStyles.h4.copyWith(fontSize: 16)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFF0FDF4)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: RichText(
              text: TextSpan(
                style: AppTextStyles.body,
                children: _highlightCorrections(result.correctedText, result.changes),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Splits [text] into spans, styling any word/phrase that appears in
  /// [changes] (the corrected side of a suggestion) so the fixed spots
  /// stand out right where they read in context -- a free visual payoff
  /// that needs no image generation.
  List<TextSpan> _highlightCorrections(String text, List<WritingHelperChange> changes) {
    final corrected = changes.map((c) => c.corrected.trim()).where((w) => w.isNotEmpty).toSet();
    if (corrected.isEmpty) {
      return [TextSpan(text: text)];
    }

    // Longest phrases first, so a multi-word correction isn't shadowed by
    // a shorter one that happens to be a substring of it.
    final sorted = corrected.toList()..sort((a, b) => b.length.compareTo(a.length));
    final pattern = sorted.map(RegExp.escape).join('|');
    final regex = RegExp(r'\b(' + pattern + r')\b', caseSensitive: false);

    final spans = <TextSpan>[];
    var last = 0;
    for (final match in regex.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      spans.add(TextSpan(
        text: text.substring(match.start, match.end),
        style: TextStyle(
          color: ThemedColors.fg(const Color(0xFF047857)),
          fontWeight: FontWeight.w700,
          backgroundColor: ThemedColors.bg(const Color(0xFFD1FAE5)),
        ),
      ));
      last = match.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    return spans;
  }
}

// ─────────────────────────────────────────
// CANVAS PAINTER
// ─────────────────────────────────────────
class _WritingCanvasPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  const _WritingCanvasPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ThemedColors.fg(const Color(0xFF333333))
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      for (var i = 0; i < stroke.length - 1; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WritingCanvasPainter oldDelegate) => true;
}