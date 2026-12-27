import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/device_performance.dart';
import 'package:plezy/services/home_carousel_policy.dart';

void main() {
  test('only Windows reduced effects suppress automatic Home scrolling', () {
    for (final isWindows in [false, true]) {
      for (final effects in VisualEffectsSetting.values) {
        expect(
          suppressHomeCarouselAutoScroll(isWindows: isWindows, effects: effects),
          isWindows && effects == VisualEffectsSetting.reduced,
          reason: 'isWindows=$isWindows effects=$effects',
        );
      }
    }
  });
}
