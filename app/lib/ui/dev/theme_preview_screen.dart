import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_card.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';

/// Temporary screen to check the theme. Remove when the real routes land.
class ThemePreviewScreen extends StatelessWidget {
  const ThemePreviewScreen({super.key});

  static const List<(String, String, Color)> _colors = [
    ('Teal', '#0D9488', AppColors.teal),
    ('Teal 700', '#0F766E', AppColors.teal700),
    ('Teal 900', '#134E4A', AppColors.teal900),
    ('Coral', '#FB7185', AppColors.coral),
    ('Very light teal', '#F0FDFA', AppColors.veryLightTeal),
    ('Card gray', '#F5F6F7', AppColors.cardGray),
    ('Ink', '#111827', AppColors.ink),
    ('Gray (secondary text)', '#4B5563', AppColors.gray),
    ('Amber', '#B45309', AppColors.amber),
    ('Red', '#B91C1C', AppColors.red),
  ];

  @override
  Widget build(BuildContext context) {
    void noop() {}

    return Scaffold(
      appBar: AppBar(title: const Text('Theme preview')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.gutter,
            vertical: AppSpacing.s16,
          ),
          children: [
            const _SectionTitle('Buttons'),
            PrimaryButton(label: 'Primary button', onPressed: noop),
            const SizedBox(height: AppSpacing.s16),
            PrimaryButton(
              label: 'Primary with icon',
              icon: Icons.pets,
              onPressed: noop,
            ),
            const SizedBox(height: AppSpacing.s16),
            const PrimaryButton(label: 'Primary disabled', onPressed: null),
            const SizedBox(height: AppSpacing.s16),
            SecondaryButton(label: 'Secondary button', onPressed: noop),
            const SizedBox(height: AppSpacing.s16),
            const SecondaryButton(label: 'Secondary disabled', onPressed: null),
            const SizedBox(height: AppSpacing.s8),
            Center(
              child: TextButton(
                onPressed: noop,
                child: const Text('Text link'),
              ),
            ),
            const _SectionTitle('Text styles'),
            Text(
              'Display 32',
              style: AppTextStyles.display.copyWith(color: AppColors.teal),
            ),
            const Text('Headline 24', style: AppTextStyles.headline),
            const Text('Title 20', style: AppTextStyles.title),
            const Text(
              'Body 16: your pet\'s health',
              style: AppTextStyles.body,
            ),
            const Text('Body small 14', style: AppTextStyles.bodySmall),
            const Text('Caption 12', style: AppTextStyles.caption),
            const SizedBox(height: AppSpacing.s16),
            const Row(
              children: [
                _WeightSample('400', FontWeight.w400),
                _WeightSample('500', FontWeight.w500),
                _WeightSample('600', FontWeight.w600),
                _WeightSample('700', FontWeight.w700),
                _WeightSample('800', FontWeight.w800),
              ],
            ),
            const _SectionTitle('Cards'),
            const AppCard(
              radius: AppRadius.cardSmall,
              child: Text('Radius 18', style: AppTextStyles.body),
            ),
            const SizedBox(height: AppSpacing.s16),
            AppCard(
              onTap: noop,
              child: const Text(
                'Radius 24, tappable',
                style: AppTextStyles.body,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            const AppCard(
              radius: AppRadius.cardLarge,
              color: AppColors.veryLightTeal,
              child: Row(
                children: [
                  Icon(Icons.favorite),
                  SizedBox(width: AppSpacing.s8),
                  Text('Radius 28, light teal', style: AppTextStyles.body),
                ],
              ),
            ),
            const _SectionTitle('Colors'),
            for (final (name, hex, color) in _colors)
              _SwatchRow(name: name, hex: hex, color: color),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.s24,
        bottom: AppSpacing.s16,
      ),
      child: Text(text, style: AppTextStyles.title),
    );
  }
}

class _WeightSample extends StatelessWidget {
  const _WeightSample(this.label, this.weight);

  final String label;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: AppTextStyles.title.copyWith(fontWeight: weight),
      ),
    );
  }
}

class _SwatchRow extends StatelessWidget {
  const _SwatchRow({
    required this.name,
    required this.hex,
    required this.color,
  });

  final String name;
  final String hex;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: Row(
        children: [
          Container(
            width: AppSpacing.s40,
            height: AppSpacing.s40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppSpacing.s8),
              border: Border.all(color: AppColors.cardGray),
            ),
          ),
          const SizedBox(width: AppSpacing.s16),
          Expanded(child: Text(name, style: AppTextStyles.bodySmall)),
          Text(hex, style: AppTextStyles.caption),
        ],
      ),
    );
  }
}
