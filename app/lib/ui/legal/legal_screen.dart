import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';

enum LegalDocument {
  terms('Terms', AppAssets.legalTerms),
  privacy('Privacy Policy', AppAssets.legalPrivacy);

  const LegalDocument(this.title, this.asset);

  final String title;
  final String asset;
}

/// Terms or Privacy Policy as plain text from assets/legal (Phase 1
/// placeholders). Open in every session state, even before an account.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.document});

  static const String draftBanner = 'DRAFT – Phase 1 school project';

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      onBack: () => context.canPop()
          ? context.pop()
          : context.goNamed(AppRouteNames.splash),
      children: [
        AuthHeader(title: document.title),
        const SizedBox(height: AppSpacing.s16),
        Container(
          padding: const EdgeInsets.all(AppSpacing.s16),
          decoration: BoxDecoration(
            color: AppColors.veryLightTeal,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            draftBanner,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.teal900,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        FutureBuilder<String>(
          future: DefaultAssetBundle.of(context).loadString(document.asset),
          builder: (context, snapshot) {
            final String? text = snapshot.data;
            // A local asset: it's there almost at once, so no spinner.
            if (text == null) return const SizedBox.shrink();
            return Text(
              text
                  .replaceAll('{policyVersion}', currentPolicyVersion)
                  .replaceAll('{privacyEmail}', privacyOfficerEmail)
                  .trim(),
              style: AppTextStyles.body,
            );
          },
        ),
      ],
    );
  }
}
