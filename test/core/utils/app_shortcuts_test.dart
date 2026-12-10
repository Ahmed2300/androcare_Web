// test/core/utils/app_shortcuts_test.dart
import 'package:elajtech/core/utils/app_shortcuts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildAppShortcuts', () {
    test('on web removes all directional focus traversal intents', () {
      final shortcuts = buildAppShortcuts(isWeb: true);

      expect(
        shortcuts.values.whereType<DirectionalFocusIntent>(),
        isEmpty,
        reason:
            'أسهم التنقل الاتجاهي تمر عبر popOrInvalidate في focus_traversal.dart '
            'التي ترمي "Null check operator" عند سباقها مع إعادة البناء — يُحظر تفعيلها على الويب',
      );
    });

    test('on web keeps Tab/Tab-reverse focus traversal intact', () {
      final shortcuts = buildAppShortcuts(isWeb: true);

      expect(shortcuts.values.whereType<NextFocusIntent>(), isNotEmpty);
      expect(shortcuts.values.whereType<PreviousFocusIntent>(), isNotEmpty);
    });

    test('off web returns platform defaults untouched', () {
      final shortcuts = buildAppShortcuts(isWeb: false);

      expect(shortcuts, same(WidgetsApp.defaultShortcuts));
      expect(shortcuts.values.whereType<DirectionalFocusIntent>(), isNotEmpty);
    });

    test('does not mutate the framework defaults map', () {
      final before = WidgetsApp.defaultShortcuts.length;

      buildAppShortcuts(isWeb: true);

      expect(WidgetsApp.defaultShortcuts.length, before);
    });
  });

  group('buildAppActions', () {
    test('on web maps DirectionalFocusIntent to DoNothingAction', () {
      final actions = buildAppActions(isWeb: true);

      expect(
        actions[DirectionalFocusIntent],
        isA<DoNothingAction>(),
        reason:
            'اختصارات _webShortcuts المتداخلة في dropdown.dart تولّد DirectionalFocusIntent '
            'بمعزل عن shortcuts التطبيق — تخطيطها في actions هو القانية التي تسدّ القناة الثانية',
      );
    });

    test('on web keeps other default actions (activate, tab, scroll…)', () {
      final actions = buildAppActions(isWeb: true);
      final defaults = WidgetsApp.defaultActions;

      for (final type in defaults.keys) {
        expect(actions.containsKey(type), isTrue, reason: '$type مفقود');
      }
    });

    test('off web returns default actions untouched', () {
      final actions = buildAppActions(isWeb: false);

      expect(
        actions[DirectionalFocusIntent],
        isNot(isA<DoNothingAction>()),
      );
    });
  });
}
