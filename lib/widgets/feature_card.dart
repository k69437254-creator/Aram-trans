import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../core/theme.dart';

class FeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int index;
  final bool highlighted;

  const FeatureCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.index,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: highlighted ? AppColors.gradientGold : AppColors.gradientCard,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: highlighted ? AppColors.gold : Colors.white.withOpacity(0.06),
          ),
          boxShadow: [
            BoxShadow(
              color: (highlighted ? AppColors.gold : AppColors.indigo).withOpacity(0.18),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(highlighted ? 0.25 : 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon,
                  color: highlighted ? const Color(0xFF231806) : AppColors.gold, size: 26),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: highlighted ? const Color(0xFF231806) : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12.5,
                color: highlighted ? const Color(0xFF4A3A14) : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    )
        .animate(delay: (80 * index).ms)
        .fadeIn(duration: 420.ms)
        .slideY(begin: 0.18, end: 0, curve: Curves.easeOutCubic);
  }
}
