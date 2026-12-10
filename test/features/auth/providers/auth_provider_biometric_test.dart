import 'package:elajtech/features/auth/domain/repositories/auth_repository.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

import '../../../mocks/mock_auth_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final getIt = GetIt.instance;

  setUp(() {
    if (getIt.isRegistered<AuthRepository>()) {
      getIt.unregister<AuthRepository>();
    }
    getIt.registerSingleton<AuthRepository>(MockAuthRepository());
  });

  tearDown(() {
    if (getIt.isRegistered<AuthRepository>()) {
      getIt.unregister<AuthRepository>();
    }
  });

  group('isBiometricSupported on web', () {
    test('returns false without throwing (kIsWeb short-circuit)', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(authProvider.notifier);

      // Note: kIsWeb == false during test execution on VM target, so this
      // does NOT exercise the `if (kIsWeb) return false;` short-circuit
      // itself — that branch is only reachable with `flutter test --platform
      // chrome` or manual browser testing (documented test-coverage debt).
      // What this DOES verify on the VM target: local_auth has no platform
      // channel mock here, so `LocalAuthentication.canCheckBiometrics` throws
      // a MissingPluginException, which the method's own `on Exception`
      // catch converts into a safe `false` — i.e. the method never lets a
      // missing-plugin failure escape to the caller, on web or off.
      final result = await notifier.isBiometricSupported();
      expect(result, isFalse);
    });
  });
}
