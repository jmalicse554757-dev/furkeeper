import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'package:furkeeper/data/services/file_share_service.dart';

void main() {
  test('shareMessage: text only, no file, nothing written to disk', () async {
    final List<ShareParams> sent = [];
    bool tempAsked = false;
    final SharePlusFileShareService service = SharePlusFileShareService(
      tempDir: () async {
        tempAsked = true;
        return Directory.systemTemp;
      },
      send: (ShareParams p) async {
        sent.add(p);
        return null;
      },
    );
    await service.shareMessage(text: 'Clinic\nhttps://x', subject: 'Clinic');
    expect(sent.single.text, 'Clinic\nhttps://x');
    expect(sent.single.subject, 'Clinic');
    expect(sent.single.files, isNull);
    expect(tempAsked, isFalse);
  });

  test('shareMessage: a failed sheet is passed on to the caller', () async {
    final SharePlusFileShareService service = SharePlusFileShareService(
      send: (ShareParams p) async => throw StateError('no share sheet'),
    );
    await expectLater(service.shareMessage(text: 'x'), throwsStateError);
  });
}
