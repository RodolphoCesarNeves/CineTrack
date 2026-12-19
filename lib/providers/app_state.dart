import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_item.dart';
import '../repositories/media_repository.dart';
import '../services/api_credentials_store.dart';
import '../services/media_api_client.dart';

class AppState extends ChangeNotifier {
  AppState({MediaRepository? mediaRepository, ApiCredentialsStore? credentialsStore})
      : _mediaRepository = mediaRepository,
        _credentialsStore = credentialsStore ?? SecureApiCredentialsStore() {
    ready = _load();
  }

  static const _itemsKey = 'cinetrack.media_items.v1';
  static const _themeKey = 'cinetrack.theme_mode.v1';
  static const _listsKey = 'cinetrack.user_lists.v1';
  static const _tmdbKey = 'cinetrack.api.tmdb';
  static const _traktKey = 'cinetrack.api.trakt';

  MediaRepository? _mediaRepository;
  final ApiCredentialsStore _credentialsStore;
  List<MediaItem> searchResults = const [];
  bool isSearching = false;
  String? searchError;

  late final Future<void> ready;
  ThemeMode themeMode = ThemeMode.dark;
  int selectedTab = 0;
  bool isLoading = true;
  String? persistenceError;
  Future<void> _writeQueue = Future<void>.value();
  final List<Map<String, dynamic>> _userLists = [];
  List<Map<String, dynamic>> get userLists => _userLists.map((list) => Map<String, dynamic>.unmodifiable(list)).toList(growable: false);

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
      final savedLists = prefs.getString(_listsKey);
      if (savedLists != null) {
        final decodedLists = jsonDecode(savedLists);
        if (decodedLists is List) {
          _userLists
            ..clear()
            ..addAll(decodedLists.whereType<Map>().map((row) {
              final map = Map<String, dynamic>.from(row);
              map['item_ids'] = (map['item_ids'] as List? ?? const []).whereType<String>().toList();
              return map;
            }).where((row) => row['id'] is String && row['name'] is String));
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

  Future<void> saveApiCredentials({required String tmdbKey, required String traktClientId}) async {
    final tmdb = tmdbKey.trim();
    final trakt = traktClientId.trim();
    if (tmdb.isNotEmpty) await _credentialsStore.write(_tmdbKey, tmdb);
    if (trakt.isNotEmpty) await _credentialsStore.write(_traktKey, trakt);
    _mediaRepository = null;
    notifyListeners();
  }

  Future<void> clearApiCredentials() async {
    await _credentialsStore.delete(_tmdbKey);
    await _credentialsStore.delete(_traktKey);
    _mediaRepository = null;
    notifyListeners();
  }

  bool isLoadingSeasons(String id) => _loadingSeasonIds.contains(id);
  final Set<String> _loadingSeasonIds = {};

  Future<void> loadSeasons(String mediaId) async {
    final index = _items.indexWhere((item) => item.id == mediaId);
    if (index < 0 || _items[index].type != MediaType.series ||
        _items[index].seasons.isNotEmpty || _loadingSeasonIds.contains(mediaId)) return;
    _loadingSeasonIds.add(mediaId);
    notifyListeners();
    try {
      var repository = _mediaRepository;
      if (repository == null) {
        final tmdb = await _credentialsStore.read(_tmdbKey) ?? '';
        final trakt = await _credentialsStore.read(_traktKey) ?? '';
        repository = MediaRepository(client: MediaApiClient(), tmdbKey: tmdb, traktClientId: trakt);
        _mediaRepository = repository;
      }
      final seasons = await repository.fetchSeasons(mediaId);
      final current = _items.indexWhere((item) => item.id == mediaId);
      if (current >= 0 && seasons.isNotEmpty) {
        _items[current] = _items[current].copyWith(seasons: seasons);
        await _persist();
      }
    } finally {
      _loadingSeasonIds.remove(mediaId);
      notifyListeners();
    }
  }

  Future<void> toggleEpisodeWatched(String mediaId, String seasonId, String episodeId) async {
    final index = _items.indexWhere((item) => item.id == mediaId);
    if (index < 0) return;
    final item = _items[index];
    final seasons = item.seasons.map((season) {
      if (season.id != seasonId) return season;
      return season.copyWith(episodes: season.episodes.map((episode) =>
        episode.id == episodeId ? episode.copyWith(isWatched: !episode.isWatched) : episode).toList());
    }).toList();
    final watched = seasons.fold(0, (sum, season) => sum + season.watchedCount);
    final total = seasons.fold(0, (sum, season) => sum + season.episodes.length);
    _items[index] = item.copyWith(seasons: seasons, watchedEpisodes: watched, totalEpisodes: total);
    notifyListeners();
    await _persist();
  }

  Future<void> markSeasonWatched(String mediaId, String seasonId, bool watched) async {
    final index = _items.indexWhere((item) => item.id == mediaId);
    if (index < 0) return;
    final item = _items[index];
    final seasons = item.seasons.map((season) => season.id != seasonId ? season :
      season.copyWith(episodes: season.episodes.map((episode) => episode.copyWith(isWatched: watched)).toList())).toList();
    final watchedCount = seasons.fold(0, (sum, season) => sum + season.watchedCount);
    final total = seasons.fold(0, (sum, season) => sum + season.episodes.length);
    _items[index] = item.copyWith(seasons: seasons, watchedEpisodes: watchedCount, totalEpisodes: total);
    notifyListeners();
    await _persist();
  }

  Future<void> searchMedia(String query, {String type = 'multi'}) async {
    final term = query.trim();
    if (term.isEmpty) {
      searchResults = const [];
      searchError = null;
      notifyListeners();
      return;
    }
    isSearching = true;
    searchError = null;
    notifyListeners();
    try {
      var repository = _mediaRepository;
      if (repository == null) {
        final tmdb = await _credentialsStore.read(_tmdbKey) ?? '';
        final trakt = await _credentialsStore.read(_traktKey) ?? '';
        repository = MediaRepository(
          client: MediaApiClient(),
          tmdbKey: tmdb,
          traktClientId: trakt,
        );
        _mediaRepository = repository;
      }
      final response = await repository.search(term, type: type);
      searchResults = response == null
          ? const []
          : repository.normalizeResults(response, requestedType: type);
      if (searchResults.isEmpty) {
        searchError = 'Nenhum resultado encontrado. Confira a conexão ou configure uma chave TMDB/Trakt.';
      }
    } catch (_) {
      searchResults = const [];
      searchError = 'Não foi possível pesquisar agora. Verifique sua conexão e tente novamente.';
    } finally {
      isSearching = false;
      notifyListeners();
    }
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

  Future<void> createList(String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    if (_userLists.any((list) => (list['name'] as String).toLowerCase() == cleanName.toLowerCase())) {
      throw ArgumentError('Já existe uma lista com esse nome.');
    }
    _userLists.add({
      'id': 'list-${DateTime.now().microsecondsSinceEpoch}',
      'name': cleanName,
      'item_ids': <String>[],
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    notifyListeners();
    await _persistLists();
  }

  Future<void> deleteList(String id) async {
    final before = _userLists.length;
    _userLists.removeWhere((list) => list['id'] == id);
    if (_userLists.length == before) return;
    notifyListeners();
    await _persistLists();
  }

  Future<void> toggleItemInList(String listId, String mediaId) async {
    final index = _userLists.indexWhere((list) => list['id'] == listId);
    if (index < 0 || !_items.any((item) => item.id == mediaId)) return;
    final ids = List<String>.from(_userLists[index]['item_ids'] as List);
    if (ids.contains(mediaId)) {
      ids.remove(mediaId);
    } else {
      ids.add(mediaId);
    }
    _userLists[index] = {
      ..._userLists[index],
      'item_ids': ids,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    notifyListeners();
    await _persistLists();
  }

  List<MediaItem> itemsInList(String listId) {
    final index = _userLists.indexWhere((entry) => entry['id'] == listId);
    if (index < 0) return const [];
    final ids = (_userLists[index]['item_ids'] as List).whereType<String>().toSet();
    return _items.where((item) => ids.contains(item.id)).toList(growable: false);
  }

  Future<void> _persistLists() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(_listsKey, jsonEncode(_userLists));
      if (!ok) throw StateError('O armazenamento local recusou a gravação das listas.');
    } catch (error) {
      persistenceError = 'Falha ao salvar listas: $error';
      notifyListeners();
    }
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
