import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_speech_bubble.dart';

void main() {
  testWidgets('light bubble uses prototype white background and ink text', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: BuddySpeechBubble(text: 'Hello, I’m Mochi!'),
          ),
        ),
      ),
    );

    final Container bubble = tester.widget(
      find.byKey(const Key('buddySpeechBubble')),
    );
    expect((bubble.decoration! as BoxDecoration).color, AppColors.white);
    final Text text = tester.widget(find.text('Hello, I’m Mochi!'));
    expect(text.style!.color, AppColors.ink);
    expect(text.style!.fontFamily, AppTextStyles.fontFamily);
    expect(text.style!.fontSize, 14);
  });

  testWidgets('dark bubble switches to slate background and white text', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BuddySpeechBubble(text: 'Yawn…', dark: true)),
      ),
    );

    final Container bubble = tester.widget(
      find.byKey(const Key('buddySpeechBubble')),
    );
    expect(
      (bubble.decoration! as BoxDecoration).color,
      const Color(0xFF334155),
    );
    expect(
      tester.widget<Text>(find.text('Yawn…')).style!.color,
      AppColors.white,
    );
  });
}
