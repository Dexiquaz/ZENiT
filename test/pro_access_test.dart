import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zenit/core/providers/pro_access_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('legacy and simulated unlocks cannot become store entitlement', () async {
    FlutterSecureStorage.setMockInitialValues({'entitlement_pro_unlocked': 'true'});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final access = container.read(proAccessProvider.notifier);
    final devMode = container.read(devModeProvider.notifier);

    expect(await container.read(proAccessProvider.future), isFalse);
    expect(await container.read(devModeProvider.future), isFalse);
    await access.setProForTesting(true);
    expect(container.read(proAccessProvider).value, isFalse);

    await devMode.setDevMode(true);
    await access.setProForTesting(true);
    expect(container.read(proAccessProvider).value, isTrue);
    final nextSession = ProviderContainer();
    addTearDown(nextSession.dispose);
    expect(await nextSession.read(proAccessProvider.future), isFalse);

    await devMode.setDevMode(false);
    expect(container.read(proAccessProvider).value, isFalse);
  });
}
