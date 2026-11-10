import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';

class SetPinScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const SetPinScreen({super.key, required this.onComplete});

  @override
  State<SetPinScreen> createState() => _SetPinScreenState();
}

enum _PINStep { set, confirm, success }

class _SetPinScreenState extends State<SetPinScreen> {
  _PINStep _step = _PINStep.set;
  String _pin = '';
  String _confirmPin = '';
  String _initialPin = '';
  String _error = '';

  String get _currentPin => _step == _PINStep.set ? _pin : _confirmPin;

  void _handleDigit(String digit) {
    setState(() {
      if (_step == _PINStep.set && _pin.length < 4) {
        _pin += digit;
        if (_pin.length == 4) _onPinComplete();
      } else if (_step == _PINStep.confirm && _confirmPin.length < 4) {
        _confirmPin += digit;
        if (_confirmPin.length == 4) _onConfirmComplete();
      }
    });
  }

  void _onPinComplete() {
    _initialPin = _pin;
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) setState(() => _step = _PINStep.confirm);
    });
  }

  Future<void> _onConfirmComplete() async {
    if (_confirmPin == _initialPin) {
      // 1. Show loading state if desired (optional, but good UX)

      try {
        // 2. Save the PIN (hashed server-side)
        await supabase.rpc('set_parent_pin', params: {'p_pin': _confirmPin});

        // 3. Show success screen
        if (mounted) setState(() => _step = _PINStep.success);

      } catch (e) {
        // Handle error if saving fails
        if (mounted) {
          setState(() => _error = "Failed to save PIN. Try again.");
          _resetPinState();
        }
      }
    } else {
      setState(() => _error = "PINs don't match. Please try again.");
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          _resetPinState();
        }
      });
    }
  }

  // Helper method to reset the state
  void _resetPinState() {
    setState(() {
      _pin = '';
      _confirmPin = '';
      _initialPin = '';
      _error = '';
      _step = _PINStep.set;
    });
  }

  void _handleDelete() {
    setState(() {
      if (_step == _PINStep.set && _pin.isNotEmpty) {
        _pin = _pin.substring(0, _pin.length - 1);
      } else if (_step == _PINStep.confirm && _confirmPin.isNotEmpty) {
        _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
      }
    });
  }

  void _handleClear() {
    setState(() {
      if (_step == _PINStep.set) {
        _pin = '';
      } else {
        _confirmPin = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_step == _PINStep.success) return _buildSuccess();
    return _buildPinEntry();
  }

  // ─── SUCCESS ──────────────────────────────────────────────────────────────

  Widget _buildSuccess() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 448),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: Color(0xFFDCFCE7),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_circle_outline,
                            size: 32,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'PIN Set Successfully',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Your Parent Dashboard is now protected',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: Color(0xFF6B7280),
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 32),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: widget.onComplete,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF8B5CF6),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                              ),
                              elevation: 0,
                            ),
                            child: const Text(
                              'Continue →',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── PIN ENTRY ────────────────────────────────────────────────────────────

  Widget _buildPinEntry() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 448),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Icon
                        Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEEF2FF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.lock_outline,
                            size: 32,
                            color: Color(0xFF8B5CF6),
                          ),
                        ),
                        const SizedBox(height: 16),
      
                        // Title
                        Text(
                          _step == _PINStep.set ? 'Set Your Parent PIN' : 'Confirm Your PIN',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333),
                          ),
                        ),
                        const SizedBox(height: 6),
      
                        // Subtitle
                        Text(
                          _step == _PINStep.set
                              ? 'Choose a 4-digit PIN to protect the Parent Dashboard'
                              : 'Re-enter your PIN to confirm',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                        const SizedBox(height: 24),
      
                        // PIN dots
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(4, (i) {
                            final filled = _currentPin.length > i;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: 16,
                              height: 16,
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: filled
                                    ? const Color(0xFF8B5CF6)
                                    : const Color(0xFFD1D5DB),
                                shape: BoxShape.circle,
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 12),
      
                        // Error
                        AnimatedOpacity(
                          opacity: _error.isNotEmpty ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              _error,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFFEF4444),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
      
                        // Number pad
                        _buildNumpad(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNumpad() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.6,
        children: [
          // 1–9
          ...List.generate(9, (i) => _NumpadKey(
            label: '${i + 1}',
            onTap: () => _handleDigit('${i + 1}'),
          )),
          // Clear
          _NumpadKey(
            label: 'Clear',
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6B7280),
            ),
            onTap: _handleClear,
          ),
          // 0
          _NumpadKey(label: '0', onTap: () => _handleDigit('0')),
          // Delete
          _NumpadKey(
            child: const Icon(Icons.close, size: 24, color: Color(0xFF6B7280)),
            onTap: _handleDelete,
          ),
        ],
      ),
    );
  }
}

// ─── Numpad Key ───────────────────────────────────────────────────────────────

class _NumpadKey extends StatefulWidget {
  final String? label;
  final TextStyle? labelStyle;
  final Widget? child;
  final VoidCallback onTap;

  const _NumpadKey({
    this.label,
    this.labelStyle,
    this.child,
    required this.onTap,
  });

  @override
  State<_NumpadKey> createState() => _NumpadKeyState();
}

class _NumpadKeyState extends State<_NumpadKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        decoration: BoxDecoration(
          color: _pressed ? const Color(0xFFE5E7EB) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        alignment: Alignment.center,
        child: widget.child ??
            Text(
              widget.label ?? '',
              style: widget.labelStyle ??
                  const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
            ),
      ),
    );
  }
}