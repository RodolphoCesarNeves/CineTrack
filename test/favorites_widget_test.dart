import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/providers/app_state.dart';
import 'package:cinetrack/screens/sections.dart';
import 'package:cinetrack/models/media_item.dart';
import 'support/memory_app_data_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('favorite action updates profile count and list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    await state.addMedia(const MediaItem(id: 'm1', title: 'Filme 1', type: MediaType.movie, isFavorite: true));
    await state.addMedia(const MediaItem(id: 'm2', title: 'Filme 2', type: MediaType.movie, isFavorite: true));
    await state.addMedia(const MediaItem(id: 'm3', title: 'Filme 3', type: MediaType.movie));

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(home: MoviesScreen()),
      ),
    );

    expect(state.favorites.length, 2);
    await tester.tap(find.byTooltip('Adicionar aos favoritos').first);
    await tester.pumpAndSettle();

    expect(state.favorites.length, 3);
    expect(find.byTooltip('Remover dos favoritos'), findsNWidgets(3));
  });
}
