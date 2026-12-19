import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrack/providers/app_state.dart';
import 'package:cinetrack/services/api_credentials_store.dart';
import 'support/memory_app_data_store.dart';

class _MemoryCredentials implements ApiCredentialsStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  test('API credentials are stored through the secure-store abstraction', () async {
    final store = _MemoryCredentials();
    final state = AppState(credentialsStore: store, dataStore: MemoryAppDataStore());
    await state.ready;

    await state.saveApiCredentials(
      tmdbKey: 'tmdb-secret',
      traktClientId: 'trakt-secret',
    );

    expect(store.values['cinetrack.api.tmdb'], 'tmdb-secret');
    expect(store.values['cinetrack.api.trakt'], 'trakt-secret');

    await state.clearApiCredentials();
    expect(store.values, isEmpty);
    state.dispose();
  });
}
