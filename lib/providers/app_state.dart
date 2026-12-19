import 'package:flutter/material.dart';
import '../models/media_item.dart';

class AppState extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.dark;
  int selectedTab = 0;
  final List<MediaItem> _items = [
    const MediaItem(id: 'tmdb:1001', title: 'The Last of Us', type: MediaType.series, year: 2023, totalEpisodes: 18, watchedEpisodes: 7, isFavorite: true),
    const MediaItem(id: 'tmdb:1002', title: 'The Bear', type: MediaType.series, year: 2022, totalEpisodes: 28, watchedEpisodes: 12, isFavorite: true),
    const MediaItem(id: 'tmdb:2001', title: 'Duna: Parte Dois', type: MediaType.movie, year: 2024, runtimeMinutes: 166),
  ];
  List<MediaItem> get items => List.unmodifiable(_items);
  List<MediaItem> get series => _items.where((e) => e.type == MediaType.series).toList();
  List<MediaItem> get movies => _items.where((e) => e.type == MediaType.movie).toList();
  List<MediaItem> get favorites => _items.where((e) => e.isFavorite).toList();
  int get watchedEpisodes => series.fold(0, (n, e) => n + e.watchedEpisodes);
  int get watchedMovies => movies.where((e) => e.isWatched).length;

  void toggleTheme() {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
  }
  void selectTab(int value) { selectedTab = value; notifyListeners(); }
  void toggleFavorite(String id) => _replace(id, (e) => e.copyWith(isFavorite: !e.isFavorite));
  void toggleMovieWatched(String id) => _replace(id, (e) => e.copyWith(isWatched: !e.isWatched));
  void markNextEpisode(String id) => _replace(id, (e) => e.copyWith(
    watchedEpisodes: (e.watchedEpisodes + 1).clamp(0, e.totalEpisodes),
  ));
  void _replace(String id, MediaItem Function(MediaItem) transform) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0) return;
    _items[index] = transform(_items[index]);
    notifyListeners();
  }
}
