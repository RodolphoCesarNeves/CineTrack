import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/providers/app_state.dart';
import 'package:cinetrack/models/media_item.dart';
import 'support/memory_app_data_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('personal lists and membership persist across app state recreation', () async {
    SharedPreferences.setMockInitialValues({});
    final store = MemoryAppDataStore();
    final first = AppState(dataStore: store);
    await first.addMedia(const MediaItem(id: 'tmdb:2001', title: 'Duna: Parte Dois', type: MediaType.movie));
    await first.ready;
    await first.createList('Para assistir');
    final id = first.userLists.single['id'] as String;
    await first.toggleItemInList(id, 'tmdb:2001');

    final restored = AppState(dataStore: store);
    await restored.ready;
    expect(restored.userLists, hasLength(1));
    expect(restored.userLists.single['name'], 'Para assistir');
    expect(restored.itemsInList(id).single.title, 'Duna: Parte Dois');

    await restored.deleteList(id);
    final afterDelete = AppState(dataStore: store);
    await afterDelete.ready;
    expect(afterDelete.userLists, isEmpty);
  });

  test('duplicate list names are rejected without creating a second list', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    await state.createList('Favoritos');
    await expectLater(state.createList('favoritos'), throwsArgumentError);
    expect(state.userLists, hasLength(1));
  });
}
