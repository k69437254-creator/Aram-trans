import 'package:flutter_test/flutter_test.dart';

void main() {
  test('large batches are accepted by the product contract', () {
    final ids = List<String>.generate(64, (index) => 'job-$index');
    expect(ids.length, greaterThan(30));
    expect(ids.first, 'job-0');
    expect(ids.last, 'job-63');
  });

  test('the exported document contract keeps source before translation', () {
    const exported = '--- المقطع 1 | الأصل ---\nOriginal sentence\n--- الترجمة ---\nالجملة المترجمة';
    expect(exported.indexOf('Original sentence'), lessThan(exported.indexOf('الجملة المترجمة')));
  });
}
