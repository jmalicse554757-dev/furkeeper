import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/services/clinic_firestore_service.dart';

void main() {
  test('a clinic query reads at most 50 docs (Master Plan 15.6 #4, F5)', () {
    expect(clinicsPerQuery, lessThanOrEqualTo(50));
    expect(clinicsPerQuery, greaterThan(0));
  });
}
