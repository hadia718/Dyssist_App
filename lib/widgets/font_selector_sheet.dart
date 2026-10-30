import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/font_provider.dart';

import '../theme/themed_colors.dart';
class FontSelectorSheet extends StatelessWidget {
  const FontSelectorSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const FontSelectorSheet(),
    );
  }

  static const Map<String, String> _fonts = {
    'Nunito': 'Nunito (Standard)',
    'OpenDyslexic': 'OpenDyslexic Regular',
    'OpenDyslexic3': 'OpenDyslexic3 Bold',
    'OpenDyslexicAlta': 'OpenDyslexic Alta',
  };

  @override
  Widget build(BuildContext context) {
    final fontProvider = Provider.of<FontProvider>(context);

    return Container(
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
            'Choose Display Font 🔤',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: ThemedColors.fg(const Color(0xFF333333)),
            ),
          ),
          const SizedBox(height: 16),
          ..._fonts.entries.map((entry) {
            final isSelected = fontProvider.fontFamily == entry.key;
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
                fontProvider.setFont(entry.key);
                Navigator.pop(context);
              },
            );
          }),
        ],
      ),
    );
  }
}