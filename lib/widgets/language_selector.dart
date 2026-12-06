import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../core/theme.dart';

class LanguageSelector extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final bool allowAuto;

  const LanguageSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.allowAuto = true,
  });

  @override
  Widget build(BuildContext context) {
    final options = allowAuto ? kLanguages : kLanguages.where((l) => l.code != 'auto').toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.bgCardAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.bgCardAlt,
          icon: const Icon(Icons.expand_more_rounded, color: AppColors.gold),
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
          items: options
              .map((l) => DropdownMenuItem(value: l.code, child: Text(l.label)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class SwapLanguagesButton extends StatelessWidget {
  final VoidCallback onTap;
  const SwapLanguagesButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: const BoxDecoration(
          color: AppColors.violet,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 20),
      ),
    );
  }
}
