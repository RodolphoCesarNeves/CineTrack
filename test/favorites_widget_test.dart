import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cinetrack/providers/app_state.dart';
import 'package:cinetrack/screens/sections.dart';
import 'package:cinetrack/models/media_item.dart';
import 'package:cinetrack/models/season_episode.dart';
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
    await tester.tap(find.byTooltip('Favoritar').first);
    await tester.pumpAndSettle();

    expect(state.favorites.length, 3);
    expect(find.byTooltip('Remover favorito'), findsNWidgets(3));
  });
  testWidgets('profile favorites display poster thumbnails', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    await state.addMedia(const MediaItem(
      id: 'favorite-poster', title: 'Filme com capa', type: MediaType.movie,
      posterUrl: 'https://image.tmdb.org/t/p/w500/poster.jpg', isFavorite: true,
    ));
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state, child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
    ));
    expect(find.text('Filme com capa'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('TV Shows can mark every released episode in all seasons as watched', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    final yesterday = DateTime.now().subtract(const Duration(days: 3)).toIso8601String().substring(0, 10);
    await state.addMedia(MediaItem(
      id: 'series-bulk', title: 'Série completa', type: MediaType.series,
      status: 'Returning Series', isStarted: true,
      seasons: [
        Season(id: 's1', number: 1, name: 'Temporada 1', episodes: [
          Episode(id: 'e1', number: 1, name: 'Episódio 1', airDate: yesterday),
          Episode(id: 'e2', number: 2, name: 'Episódio 2', airDate: yesterday),
        ]),
        Season(id: 's2', number: 2, name: 'Temporada 2', episodes: [
          Episode(id: 'e3', number: 1, name: 'Episódio 3', airDate: yesterday),
        ]),
      ],
    ));
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state, child: const MaterialApp(home: Scaffold(body: WatchScreen())),
    ));
    await tester.tap(find.text('Série completa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcar como assistida'));
    await tester.pumpAndSettle();
    final series = state.items.single;
    expect(series.watchedEpisodes, 3);
    expect(series.totalEpisodes, 3);
    expect(series.seasons.expand((season) => season.episodes).every((episode) => episode.isWatched), isTrue);
  });

  testWidgets('TV Shows sorts tracking statuses and filters series', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(dataStore: MemoryAppDataStore());
    await state.ready;
    final yesterday = DateTime.now().subtract(const Duration(days: 2)).toIso8601String().substring(0, 10);
    Season season(String id, bool watched) => Season(
      id: id, number: 1, name: 'Temporada 1',
      episodes: [Episode(id: 'episode-$id', number: 1, name: 'Episódio', airDate: yesterday, isWatched: watched)],
    );
    await state.addMedia(MediaItem(
      id: 'pending', title: 'B - Pendente', type: MediaType.series,
      status: 'Returning Series', isStarted: true, seasons: [season('pending-season', false)],
    ));
    await state.addMedia(MediaItem(
      id: 'finished', title: 'C - Finalizada', type: MediaType.series,
      status: 'Ended', isStarted: true, seasons: [season('finished-season', true)],
    ));
    await state.addMedia(MediaItem(
      id: 'unstarted', title: 'A - Não iniciada', type: MediaType.series,
      status: 'Returning Series', isStarted: false, seasons: [season('unstarted-season', false)],
    ));

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state, child: const MaterialApp(home: Scaffold(body: WatchScreen())),
    ));
    await tester.pumpAndSettle();

    final unstartedY = tester.getTopLeft(find.text('A - Não iniciada')).dy;
    final pendingY = tester.getTopLeft(find.text('B - Pendente')).dy;
    final finishedY = tester.getTopLeft(find.text('C - Finalizada')).dy;
    expect(unstartedY, lessThan(pendingY));
    expect(pendingY, lessThan(finishedY));

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizadas').last);
    await tester.pumpAndSettle();
    expect(find.text('C - Finalizada'), findsOneWidget);
    expect(find.text('A - Não iniciada'), findsNothing);
    expect(find.text('B - Pendente'), findsNothing);
  });

}
