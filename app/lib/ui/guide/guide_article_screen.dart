import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/guide/guide_article_viewmodel.dart';
import 'package:furkeeper/ui/guide/widgets/draft_banner.dart';
import 'package:furkeeper/utils/care_guide.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/result.dart';

/// A guide article (screen 32, prototype v2). Only vet-reviewed, published
/// articles reach the app (BR-41); never doses (BR-42); SOS link for danger
/// signs and toxic food (BR-44).
class GuideArticleScreen extends StatelessWidget {
  const GuideArticleScreen({super.key});

  static const String sosLine = 'Tap SOS to find the nearest 24/7 vet.';
  static const String missing =
      "This article isn't available right now. It may still be under a "
      "vet's review, or you're offline.";

  /// The body without the SOS and footer lines (they get their own widgets).
  static String bodyText(Guide g) => g.body
      .split('\n')
      .where((l) => l.trim() != sosLine && l.trim() != guideFooter)
      .join('\n')
      .trim();

  @override
  Widget build(BuildContext context) {
    final GuideArticleViewModel vm = context.watch<GuideArticleViewModel>();
    final Guide? g = vm.guide;
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  AppSpacing.s24,
                  AppSpacing.gutter,
                  AppSpacing.s24,
                ),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RoundBackButton(onPressed: () => context.pop()),
                      const SizedBox(width: AppSpacing.s16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                g?.title ?? 'Pet care guide',
                                style: AppTextStyles.display.copyWith(
                                  fontSize: 28,
                                ),
                              ),
                            ),
                            if (g != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Pet care guide · ${g.minutesToRead} min read',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.gray,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s24),
                  if (vm.loading)
                    const Center(child: CircularProgressIndicator())
                  else if (g == null)
                    Text(missing, style: AppTextStyles.body)
                  else
                    ..._article(context, g),
                ],
              ),
            ),
            if (vm.canAdd)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  AppSpacing.s8,
                  AppSpacing.gutter,
                  AppSpacing.s16,
                ),
                child: PrimaryButton(
                  label: "Add to ${vm.pet!.name}'s reminders",
                  icon: Icons.notifications_none_rounded,
                  onPressed: vm.addToReminders.running
                      ? null
                      : () => _add(context, vm),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _article(BuildContext context, Guide g) => [
    // Plan B: debug dev builds only (release builds drop this branch).
    if (kDebugMode && g.draft) ...[
      const DraftBanner(),
      const SizedBox(height: AppSpacing.s16),
    ],
    MarkdownBody(
      data: bodyText(g),
      styleSheet: MarkdownStyleSheet(
        p: AppTextStyles.body.copyWith(color: AppColors.ink, height: 1.5),
        h2: AppTextStyles.title.copyWith(fontSize: 20),
        listBullet: AppTextStyles.body,
      ),
      onTapLink: (text, href, title) => _open(href),
    ),
    if (g.showsSos) ...[
      const SizedBox(height: AppSpacing.s16),
      Material(
        color: AppColors.lightCoral,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.goNamed(
            AppRouteNames.vets,
            queryParameters: {'sos': '1'},
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s16),
            child: Row(
              children: [
                const Icon(Icons.emergency_rounded, color: AppColors.red),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    sosLine,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.red,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
    const SizedBox(height: AppSpacing.s24),
    Text(
      'Sources',
      style: AppTextStyles.caption.copyWith(
        color: AppColors.gray,
        fontWeight: FontWeight.w800,
      ),
    ),
    const SizedBox(height: 4),
    for (final String url in g.sourceUrls)
      InkWell(
        onTap: () => _open(url),
        // X7: a source line is 20-24 dp of text, so give the link a 48 dp
        // tall tap area (Android's minimum) instead of the 6 dp padding it
        // used to have, which measured 752x32.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              Uri.tryParse(url)?.host ?? url,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.teal700,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ),
    const SizedBox(height: AppSpacing.s8),
    if (g.reviewedAt case final DateTime at)
      Text(
        'Reviewed by ${g.reviewedBy} on ${shortDate(at)}',
        style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
      ),
    const SizedBox(height: AppSpacing.s16),
    Text(
      guideFooter,
      style: AppTextStyles.bodySmall.copyWith(
        color: AppColors.gray,
        fontWeight: FontWeight.w600,
      ),
    ),
  ];

  static Future<void> _open(String? href) async {
    final Uri? uri = href == null ? null : Uri.tryParse(href);
    if (uri == null || uri.scheme != 'https') return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _add(BuildContext context, GuideArticleViewModel vm) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await vm.addToReminders.execute();
    final Result<int>? r = vm.addToReminders.result;
    final String name = vm.pet?.name ?? 'your pet';
    final String text = switch (r) {
      Ok<int>(value: 0) => "Already in $name's reminders.",
      Ok<int>(value: final n) =>
        'Added $n suggested ${n == 1 ? 'reminder' : 'reminders'} for $name. '
            "Your vet's dates always win.",
      _ => "Couldn't add them. Please try again.",
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}
