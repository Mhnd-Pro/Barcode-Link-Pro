import 'package:barcode_link_protocol/app_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppUpdateService.isNewerVersion', () {
    test('compares each numeric version component', () {
      expect(AppUpdateService.isNewerVersion('1.10.0', '1.9.9'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.6.6', '1.6.5'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.6.4', '1.6.5'), isFalse);
      expect(AppUpdateService.isNewerVersion('1.6.5', '1.6.5'), isFalse);
    });

    test('accepts a v prefix on release tags', () {
      expect(AppUpdateService.isNewerVersion('v2.0.0', '1.9.9'), isTrue);
    });
  });
}
