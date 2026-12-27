import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/providers/app_state.dart';
import 'support/memory_app_data_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('personal rating is independent from catalogue rating and survives reload', () async {
    final store = MemoryAppDataStore();
    final first = AppState(dataStore: store);
    await first.ready;
    await first.addMedia(const MediaItem(
      id: 'tmdb:603',
      title: 'Matrix',
      type: MediaType.movie,
      rating: 8.7,
    ));

    await first.rateMedia('tmdb:603', 5);
    expect(first.items.single.rating, 8.7);
    expect(first.items.single.personalRating, 5);

    final restored = AppState(dataStore: store);
    await restored.ready;
    expect(restored.items.single.rating, 8.7);
    expect(restored.items.single.personalRating, 5);
  });

  test('personal rating rejects values outside one to five', () async {
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    await state.addMedia(const MediaItem(
      id: 'tmdb:603',
      title: 'Matrix',
      type: MediaType.movie,
    ));

    await expectLater(state.rateMedia('tmdb:603', 0), throwsRangeError);
    await expectLater(state.rateMedia('tmdb:603', 6), throwsRangeError);
    expect(state.items.single.personalRating, isNull);
  });

  test('rating a missing library item does not create a record', () async {
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    await state.rateMedia('tmdb:missing', 4);
    expect(state.items, isEmpty);
  });
}
