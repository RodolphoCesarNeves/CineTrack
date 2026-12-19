import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_item.dart';

class AppState extends ChangeNotifier {
  AppState() {
    ready = _load();
  }

  static const _itemsKey = 'cinetrack.media_items.v1';
  static const _themeKey = 'cinetrack.theme_mode.v1';

  late final Future<void> ready;
  ThemeMode themeMode = ThemeMode.dark;
  int selectedTab = 0;
  bool isLoading = true;
  String? persistenceError;
  Future<void> _writeQueue = Future<void>.value();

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

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_itemsKey);
      if (stored != null) {
        final decoded = jsonDecode(stored);
        if (decoded is List) {
          final restored = decoded
              .whereType<Map>()
              .map((row) => MediaItem.fromJson(Map<String, dynamic>.from(row)))
              .toList();
          _items
            ..clear()
            ..addAll(restored);
        }
      }
      final savedTheme = prefs.getString(_themeKey);
      if (savedTheme == ThemeMode.light.name) themeMode = ThemeMode.light;
      if (savedTheme == ThemeMode.dark.name) themeMode = ThemeMode.dark;
    } catch (error) {
      persistenceError = 'Não foi possível carregar os dados salvos: $error';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _persist() {
    final snapshot = jsonEncode(_items.map((item) => item.toJson()).toList());
    _writeQueue = _writeQueue.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(_itemsKey, snapshot);
      if (!ok) throw StateError('O armazenamento local recusou a gravação.');
    }).catchError((Object error) {
      persistenceError = 'Falha ao salvar alterações: $error';
      notifyListeners();
    });
    return _writeQueue;
  }

  Future<void> toggleTheme() async {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, themeMode.name);
    } catch (error) {
      persistenceError = 'Não foi possível salvar o tema: $error';
      notifyListeners();
    }
  }

  void selectTab(int value) {
    if (value < 0 || value > 4 || value == selectedTab) return;
    selectedTab = value;
    notifyListeners();
  }

  Future<void> toggleFavorite(String id) => _replace(id, (e) => e.copyWith(isFavorite: !e.isFavorite));
  Future<void> toggleMovieWatched(String id) => _replace(id, (e) => e.copyWith(isWatched: !e.isWatched));
  Future<void> markNextEpisode(String id) => _replace(id, (e) => e.copyWith(
    watchedEpisodes: (e.watchedEpisodes + 1).clamp(0, e.totalEpisodes),
  ));

  Future<void> addMedia(MediaItem item) async {
    if (_items.any((existing) => existing.id == item.id)) return;
    _items.add(item);
    notifyListeners();
    await _persist();
  }

  Future<void> removeMedia(String id) async {
    final exists = _items.any((item) => item.id == id);
    if (exists) {
      _items.removeWhere((item) => item.id == id);
      notifyListeners();
      await _persist();
    }
  }

  Future<void> _replace(String id, MediaItem Function(MediaItem) transform) async {
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0) return;
    final updated = transform(_items[index]);
    if (updated == _items[index]) return;
    _items[index] = updated;
    notifyListeners();
    await _persist();
  }

  @override
  void dispose() {
    unawaited(_writeQueue);
    super.dispose();
  }
}
