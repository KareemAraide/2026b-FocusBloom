import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/state/app_connectivity_store.dart';

void main() {
  group('AppConnectivityStore', () {
    late AppConnectivityStore store;

    setUp(() {
      store = AppConnectivityStore.instance;
      store.stop();
      store.setOnlineForTest(true);
    });

    tearDown(() {
      store.stop();
    });

    test('reports online and checking state', () {
      expect(store.isOnline, true);
      expect(store.isOffline, false);
      expect(store.isChecking, false);
    });

    test('setOnlineForTest keeps online and offline states complementary', () {
      store.setOnlineForTest(false);
      expect(store.isOnline, false);
      expect(store.isOffline, true);

      store.setOnlineForTest(true);
      expect(store.isOnline, true);
      expect(store.isOffline, false);
    });
  });
}
