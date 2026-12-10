import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/core/di/injection_container.config.dart';
import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';

final GetIt getIt = GetIt.instance;

@InjectableInit()
Future<void> configureDependencies() async {
  getIt.init();
  // WebCallCoordinator ليست مسجَّلة عبر @lazySingleton مثل بقية خدمات lib/core/call/web
  // (نفس نمط IncomingCallRingController المُنشأة مباشرة) — تسجيل يدوي هنا (phase3 T6).
  getIt.registerLazySingleton<WebCallCoordinator>(WebCallCoordinator.new);
}
