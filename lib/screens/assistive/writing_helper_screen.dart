import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

class _Suggestion {
  final String original;
  final String corrected;
  const _Suggestion(this.original, this.corrected);
}

class WritingHelperScreen extends StatefulWidget {
  const WritingHelperScreen({super.key});

  @override
  State<WritingHelperScreen> createState() => _WritingHelperScreenState();
}

class _WritingHelperScreenState extends State<WritingHelperScreen> {
  final _controller = TextEditingController();
  bool _isChecking = false;
  bool _hasChecked = false;
  List<_Suggestion> _suggestions = [];
  @override
  void initState() {
    super.initState();
    context.read<CompanionController>().updateScreenContext({
      'screen': 'writing_helper',
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }


  void _handleUpload() {
    setState(() {
      _controller.text =
      'I love reding books. It makes me very hapyy and I learn alot.';
      _hasChecked = false;
      _suggestions = [];
    });
  }

  void _handleCheck() {
    if (_controller.text.trim().isEmpty || _isChecking) return;
    setState(() => _isChecking = true);

    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _suggestions = const [
          _Suggestion('reding', 'reading'),
          _Suggestion('hapyy', 'happy'),
          _Suggestion('alot', 'a lot'),
        ];
        _isChecking = false;
        _hasChecked = true;
      });
    });
  }

  String get _correctedText {
    String text = _controller.text;
    for (final s in _suggestions) {
      text = text.replaceAll(s.original, s.corrected);
    }
    return text;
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                        'Upload your writing or type to get help.',
                        style: TextStyle(
                            fontSize: 16,
                            color: Color(0xFF6B7280),
                            height: 1.6)),
                    const SizedBox(height: 24),
                    _buildUploadButton(),
                    const SizedBox(height: 24),
                    _buildDivider(),
                    const SizedBox(height: 24),
                    _buildTextInput(),
                    const SizedBox(height: 24),
                    _buildCheckButton(),
                    if (_hasChecked) ...[
                      const SizedBox(height: 24),
                      _buildSuggestions(),
                      const SizedBox(height: 16),
                      _buildCorrectedText(),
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
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
            bottom: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back,
                color: Color(0xFF10B981), size: 26),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          const Text('Writing Helper ✍️',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF333333))),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // UPLOAD BUTTON
  // ─────────────────────────────────────────
  Widget _buildUploadButton() {
    return GestureDetector(
      onTap: _handleUpload,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: const Color(0xFFD1FAE5), width: 2),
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
                color: const Color(0xFFD1FAE5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.upload_outlined,
                  color: Color(0xFF10B981), size: 32),
            ),
            const SizedBox(height: 16),
            const Text('Upload Image or File 📁',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333))),
            const SizedBox(height: 8),
            const Text('Upload handwritten or typed work',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6B7280),
                    height: 1.6)),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // DIVIDER
  // ─────────────────────────────────────────
  Widget _buildDivider() {
    return Row(
      children: [
        const Expanded(
            child: Divider(color: Color(0xFFE5E7EB))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('OR',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade400)),
        ),
        const Expanded(
            child: Divider(color: Color(0xFFE5E7EB))),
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
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF333333))),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          maxLines: 8,
          style: const TextStyle(
              fontSize: 16,
              color: Color(0xFF333333),
              height: 1.8),
          decoration: InputDecoration(
            hintText: 'Start writing here...',
            hintStyle: const TextStyle(
                color: Color(0xFF9CA3AF)),
            contentPadding: const EdgeInsets.all(16),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: const BorderSide(
                  color: Color(0xFFE5E7EB), width: 2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: const BorderSide(
                  color: Color(0xFFE5E7EB), width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: const BorderSide(
                  color: Color(0xFF10B981), width: 2),
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // CHECK BUTTON
  // ─────────────────────────────────────────
  Widget _buildCheckButton() {
    final enabled =
        _controller.text.trim().isNotEmpty && !_isChecking;
    return GestureDetector(
      onTap: enabled ? _handleCheck : null,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: enabled
              ? const Color(0xFF10B981)
              : const Color(0xFF9CA3AF),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isChecking)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    color: Colors.white, strokeWidth: 2),
              )
            else
              const Icon(Icons.check_circle_outline,
                  color: Colors.white, size: 22),
            const SizedBox(width: 10),
            Text(
              _isChecking ? 'Checking...' : 'Check Writing',
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // SUGGESTIONS
  // ─────────────────────────────────────────
  Widget _buildSuggestions() {
    if (_suggestions.isEmpty) return const SizedBox();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: const Color(0xFFFCD34D), width: 2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline,
              color: Color(0xFFF59E0B), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Found ${_suggestions.length} suggestion${_suggestions.length > 1 ? 's' : ''}:',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333))),
                const SizedBox(height: 10),
                for (final s in _suggestions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF6B7280),
                            height: 1.6),
                        children: [
                          const TextSpan(text: '"'),
                          TextSpan(
                              text: s.original,
                              style: const TextStyle(
                                  color: Color(0xFFEF4444),
                                  fontWeight: FontWeight.w600)),
                          const TextSpan(text: '" → "'),
                          TextSpan(
                              text: s.corrected,
                              style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.w600)),
                          const TextSpan(text: '"'),
                        ],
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

  // ─────────────────────────────────────────
  // CORRECTED TEXT
  // ─────────────────────────────────────────
  Widget _buildCorrectedText() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: const Color(0xFFD1FAE5), width: 2),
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
          const Row(
            children: [
              Icon(Icons.check_circle,
                  color: Color(0xFF10B981), size: 20),
              SizedBox(width: 10),
              Text('Corrected Text:',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333))),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(_correctedText,
                style: const TextStyle(
                    fontSize: 16,
                    color: Color(0xFF333333),
                    height: 1.8)),
          ),
        ],
      ),
    );
  }
}