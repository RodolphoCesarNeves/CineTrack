import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_item.dart';
import '../data/app_data_store.dart';
import '../repositories/media_repository.dart';
import '../services/api_credentials_store.dart';
import '../services/media_api_client.dart';
import '../services/backup_service.dart';
import '../services/backup_file_store.dart';

class AppState extends ChangeNotifier {
  AppState({MediaRepository? mediaRepository, ApiCredentialsStore? credentialsStore, AppDataStore? dataStore})
      : _mediaRepository = mediaRepository,
        _credentialsStore = credentialsStore ?? SecureApiCredentialsStore(),
        _dataStore = dataStore ?? SqliteAppDataStore() {
    ready = _load();
  }

  static const _themeKey = 'cinetrack.theme_mode.v1';
  static const _accentKey = 'cinetrack.accent_color.v1';
  static const defaultAccentColor = 0xFFE53935;
  static const _traktKey = 'cinetrack.api.trakt';
  static const _tombstonesKey = 'cinetrack.backup.tombstones.v1';

  MediaRepository? _mediaRepository;
  final ApiCredentialsStore _credentialsStore;
  final AppDataStore _dataStore;
  List<MediaItem> searchResults = const [];
  bool isSearching = false;
  String? searchError;

  late final Future<void> ready;
  ThemeMode themeMode = ThemeMode.dark;
  int accentColorValue = defaultAccentColor;
  int selectedTab = 0;
  bool isLoading = true;
  String? persistenceError;
  Future<void> _writeQueue = Future<void>.value();
  final List<Map<String, dynamic>> _userLists = [];
  List<Map<String, dynamic>> get userLists => _userLists.map((list) => Map<String, dynamic>.unmodifiable(list)).toList(growable: false);

  final List<MediaItem> _items = [];
  final List<Map<String, dynamic>> _tombstones = [];
  final BackupService _backupService = BackupService();
  final BackupFileStore _backupFiles = BackupFileStore();
  String? get linkedBackupPath => _linkedBackupPath;
  String? _linkedBackupPath;

  List<MediaItem> get items => List.unmodifiable(_items);
  List<MediaItem> get series => _items.where((e) => e.type == MediaType.series).toList();
  List<MediaItem> get trackedSeries => _items.where((e) => e.type == MediaType.series && e.isTracked).toList();
  List<MediaItem> get movies => _items.where((e) => e.type == MediaType.movie).toList();
  List<MediaItem> get favorites => _items.where((e) => e.isFavorite).toList();
  List<MediaItem> get watchlist => _items.where((e) => e.isWatchlisted).toList();
  List<MediaItem> get unstartedSeries => _items.where((e) =>
      e.type == MediaType.series && !e.isStarted && !e.isWatched && e.watchedEpisodes == 0).toList();
  List<MediaItem> get inProgressSeries => _items.where((e) =>
      e.type == MediaType.series && (e.isStarted || e.isWatched || e.watchedEpisodes > 0)).toList();
  int get watchedEpisodes => series.fold(0, (n, e) => n + e.watchedEpisodes);
  int get watchedMovies => movies.where((e) => e.isWatched).length;

  Future<void> _load() async {
    try {
      await _dataStore.initialize();
      final restored = await _dataStore.loadItems();
      final now = DateTime.now().toUtc();
      _items
        ..clear()
        ..addAll(restored.map((item) => item.copyWith(
          createdAt: item.createdAt ?? now,
          updatedAt: item.updatedAt ?? item.createdAt ?? now,
        )));
      final restoredLists = await _dataStore.loadLists();
      _userLists..clear()..addAll(restoredLists.map((row) {
        final map = Map<String, dynamic>.from(row);
        map['item_ids'] = (map['item_ids'] as List? ?? const []).whereType<String>().toList();
        return map;
      }).where((row) => row['id'] is String && row['name'] is String));
      final prefs = await SharedPreferences.getInstance();
      _tombstones
        ..clear()
        ..addAll((jsonDecode(prefs.getString(_tombstonesKey) ?? '[]') as List)
            .whereType<Map>().map((row) => Map<String, dynamic>.from(row)));
      _linkedBackupPath = await _backupFiles.linkedPath;
      accentColorValue = prefs.getInt(_accentKey) ?? defaultAccentColor;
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
    _writeQueue = _writeQueue.then((_) async {
      await _dataStore.saveItems(List<MediaItem>.from(_items));
    }).catchError((Object error) {
      persistenceError = 'Falha ao salvar alterações: $error';
      notifyListeners();
    });
    return _writeQueue;
  }

  Future<void> saveApiCredentials({required String traktClientId}) async {
    final trakt = traktClientId.trim();
    if (trakt.isNotEmpty) await _credentialsStore.write(_traktKey, trakt);
    _mediaRepository = null;
    notifyListeners();
  }

  Future<void> clearApiCredentials() async {
    // Remove the legacy client-side TMDB credential when the user clears API settings.
    await _credentialsStore.delete('cinetrack.api.tmdb');
    await _credentialsStore.delete(_traktKey);
    _mediaRepository = null;
    notifyListeners();
  }

  bool isLoadingSeasons(String id) => _loadingSeasonIds.contains(id);
  final Set<String> _loadingSeasonIds = {};
  final Set<String> _loadingMetadataIds = {};
  final Set<String> _loadedMetadataIds = {};
  bool isLoadingMetadata(String id) => _loadingMetadataIds.contains(id);
  bool hasLoadedMetadata(String id) => _loadedMetadataIds.contains(id);

  Future<void> loadMediaMetadata(String mediaId) async {
    final index = _items.indexWhere((item) => item.id == mediaId);
    if (index < 0 || !_loadingMetadataIds.add(mediaId)) return;
    final item = _items[index];
    try {
      var repository = _mediaRepository;
      if (repository == null) {
        final trakt = await _credentialsStore.read(_traktKey) ?? '';
        repository = MediaRepository(client: MediaApiClient(), traktClientId: trakt);
        _mediaRepository = repository;
      }
      final metadata = await repository.fetchMediaMetadata(mediaId, item.type);
      if (metadata == null) return;
      _loadedMetadataIds.add(mediaId);
      final current = _items.indexWhere((entry) => entry.id == mediaId);
      if (current < 0) return;
      _items[current] = _items[current].copyWith(
        status: metadata['status'] as String?,
        endYear: metadata['end_year'] as int?,
        certification: metadata['certification'] as String?,
        genreIds: (metadata['genre_ids'] as List? ?? const []).whereType<num>().map((id) => id.toInt()).toList(),
        voteCount: metadata['vote_count'] as int?,
        providerNames: (metadata['provider_names'] as List? ?? const []).whereType<String>().toList(),
        providerLogoUrls: (metadata['provider_logo_urls'] as List? ?? const []).whereType<String>().toList(),
        updatedAt: DateTime.now().toUtc(),
      );
      notifyListeners();
      await _persist();
    } catch (_) {
      // Metadata is supplemental; existing catalogue information remains usable.
    } finally {
      _loadingMetadataIds.remove(mediaId);
    }
  }

  Future<void> loadSeasons(String mediaId) async {
    final index = _items.indexWhere((item) => item.id == mediaId);
    if (index < 0 || _items[index].type != MediaType.series ||
        _items[index].seasons.isNotEmpty || _loadingSeasonIds.contains(mediaId)) return;
    _loadingSeasonIds.add(mediaId);
    notifyListeners();
    try {
      var repository = _mediaRepository;
      if (repository == null) {
        final trakt = await _credentialsStore.read(_traktKey) ?? '';
        repository = MediaRepository(client: MediaApiClient(), traktClientId: trakt);
        _mediaRepository = repository;
      }
      final seasons = await repository.fetchSeasons(mediaId);
      final current = _items.indexWhere((item) => item.id == mediaId);
      if (current >= 0 && seasons.isNotEmpty) {
        _items[current] = _items[current].copyWith(seasons: seasons, updatedAt: DateTime.now().toUtc());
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
    _items[index] = item.copyWith(seasons: seasons, watchedEpisodes: watched, totalEpisodes: total, updatedAt: DateTime.now().toUtc());
    notifyListeners();
    await _persist();
  }

  Future<void> markSeasonWatched(String mediaId, String seasonId, bool watched) async {
    final index = _items.indexWhere((item) => item.id == mediaId);
    if (index < 0) return;
    final item = _items[index];
    final seasons = item.seasons.map((season) => season.id != seasonId ? season :
      season.copyWith(episodes: season.episodes.map((episode) => episode.isReleased ? episode.copyWith(isWatched: watched) : episode).toList())).toList();
    final watchedCount = seasons.fold(0, (sum, season) => sum + season.watchedCount);
    final total = seasons.fold(0, (sum, season) => sum + season.episodes.length);
    _items[index] = item.copyWith(seasons: seasons, watchedEpisodes: watchedCount, totalEpisodes: total, updatedAt: DateTime.now().toUtc());
    notifyListeners();
    await _persist();
  }

  Future<void> markSeriesWatched(String mediaId, bool watched) async {
    final index = _items.indexWhere((item) => item.id == mediaId);
    if (index < 0) return;
    final item = _items[index];
    final seasons = item.seasons.map((season) => season.copyWith(
      episodes: season.episodes.map((episode) =>
        episode.isReleased ? episode.copyWith(isWatched: watched) : episode).toList(),
    )).toList();
    final watchedCount = seasons.fold(0, (sum, season) => sum + season.watchedCount);
    final total = seasons.fold(0, (sum, season) => sum + season.episodes.length);
    _items[index] = item.copyWith(
      seasons: seasons,
      watchedEpisodes: watchedCount,
      totalEpisodes: total,
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
    await _persist();
  }

  Future<void> searchMedia(String query, {String type = 'multi', int? year, int? genreId, String? certification, String sortBy = 'popular'}) async {
    final term = query.trim();
    if (term.isEmpty && year == null && genreId == null && certification == null && sortBy != 'rating') {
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
        final trakt = await _credentialsStore.read(_traktKey) ?? '';
        repository = MediaRepository(
          client: MediaApiClient(),
          traktClientId: trakt,
        );
        _mediaRepository = repository;
      }
      final response = await repository.search(term, type: type, year: year, genreId: genreId, certification: certification, sortBy: sortBy);
      searchResults = response == null
          ? const []
          : repository.normalizeResults(response, requestedType: type);
      if (searchResults.isEmpty) {
        searchError = switch (response?['_error']) {
          'configuration' => 'O catálogo não está configurado no servidor. Verifique o secret TMDB_API_KEY no Cloudflare.',
          'authentication' => 'A autenticação do catálogo está indisponível. Tente novamente mais tarde.',
          'rateLimited' => 'O catálogo recebeu muitas solicitações. Aguarde um pouco e tente novamente.',
          'timeout' => 'O catálogo demorou para responder. Verifique a conexão e tente novamente.',
          'network' => 'Sem conexão com o catálogo. Verifique sua internet e tente novamente.',
          'yearRequired' => 'Selecione um ano para pesquisar sem informar um título.',
          'unavailable' || 'invalidResponse' => 'O catálogo está temporariamente indisponível. Tente novamente.',
          _ => 'Nenhum resultado encontrado.',
        };
      }
    } catch (_) {
      searchResults = const [];
      searchError = 'Não foi possível pesquisar agora. Verifique sua conexão e tente novamente.';
    } finally {
      isSearching = false;
      notifyListeners();
    }
  }

  Future<void> setAccentColor(int value) async {
    accentColorValue = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_accentKey, value);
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
    final now = DateTime.now().toUtc().toIso8601String();
    _userLists.add({
      'id': 'list-${DateTime.now().microsecondsSinceEpoch}',
      'name': cleanName,
      'created_at': now,
      'item_ids': <String>[],
      'updated_at': now,
    });
    notifyListeners();
    await _persistLists();
  }

  Future<void> deleteList(String id) async {
    final before = _userLists.length;
    _userLists.removeWhere((list) => list['id'] == id);
    if (_userLists.length != before) _addTombstone('user_lists', id);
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
      await _dataStore.saveLists(_userLists.map((row) => Map<String, dynamic>.from(row)).toList());
    } catch (error) {
      persistenceError = 'Falha ao salvar listas: $error';
      notifyListeners();
    }
  }

  /// Saves a personal 1–5 star rating without overwriting the catalogue score.
  Future<void> rateMedia(String id, int stars) {
    if (stars < 1 || stars > 5) {
      throw RangeError.range(stars, 1, 5, 'stars');
    }
    return _replace(id, (item) => item.copyWith(personalRating: stars));
  }

  Future<void> startSeries(String id) => _replace(id, (e) => e.type == MediaType.series
      ? e.copyWith(isStarted: true, isTracked: true) : e);

  Future<void> toggleSeriesTracking(String id) => _replace(id, (item) =>
      item.type == MediaType.series ? item.copyWith(isTracked: !item.isTracked) : item);

  Future<void> toggleFavorite(String id) => _replace(id, (e) => e.copyWith(isFavorite: !e.isFavorite));
  Future<void> toggleWatchlist(String id) => _replace(id, (e) => e.copyWith(isWatchlisted: !e.isWatchlisted));
  Future<void> toggleMovieWatched(String id) => _replace(id, (e) => e.copyWith(isWatched: !e.isWatched));
  Future<void> markNextEpisode(String id) => _replace(id, (e) => e.copyWith(
    watchedEpisodes: (e.watchedEpisodes + 1).clamp(0, e.totalEpisodes),
  ));

  Future<void> addMedia(MediaItem item) async {
    if (_items.any((existing) => existing.id == item.id)) return;
    final now = DateTime.now().toUtc();
    _items.add(item.copyWith(
      createdAt: item.createdAt ?? now,
      updatedAt: item.updatedAt ?? now,
      isTracked: item.type == MediaType.series ? true : item.isTracked,
    ));
    notifyListeners();
    await _persist();
  }

  Future<void> removeMedia(String id) async {
    final exists = _items.any((item) => item.id == id);
    if (exists) {
      _items.removeWhere((item) => item.id == id);
      for (var index = 0; index < _userLists.length; index++) {
        final ids = List<String>.from(_userLists[index]['item_ids'] as List? ?? const []);
        if (ids.remove(id)) {
          _userLists[index] = {
            ..._userLists[index],
            'item_ids': ids,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          };
        }
      }
      unawaited(_persistLists());
      _addTombstone('media_items', id);
      notifyListeners();
      await _persist();
    }
  }

  Future<void> _replace(String id, MediaItem Function(MediaItem) transform) async {
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0) return;
    final updated = transform(_items[index]).copyWith(
      updatedAt: DateTime.now().toUtc(),
    );
    if (updated == _items[index]) return;
    _items[index] = updated;
    notifyListeners();
    await _persist();
  }


  void _addTombstone(String collection, String id) {
    final now = DateTime.now().toUtc().toIso8601String();
    _tombstones.removeWhere((row) => row['collection'] == collection && (row['record_id'] ?? row['id']) == id);
    _tombstones.add({
      'id': '$collection:$id',
      'collection': collection,
      'record_id': id,
      'deleted_at': now,
      'updated_at': now,
    });
    unawaited(_saveTombstones());
  }

  Future<void> _saveTombstones() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tombstonesKey, jsonEncode(_tombstones));
  }

  Map<String, dynamic> _backupDocument() => _backupService.createDocument(
    collections: {
      'media_items': _items.map((item) {
        final now = DateTime.now().toUtc();
        final json = item.toJson();
        json['created_at'] = (item.createdAt ?? now).toUtc().toIso8601String();
        json['updated_at'] = (item.updatedAt ?? item.createdAt ?? now).toUtc().toIso8601String();
        return json;
      }).toList(),
      'user_lists': _userLists.map((list) {
        final row = Map<String, dynamic>.from(list);
        row['updated_at'] ??= DateTime.now().toUtc().toIso8601String();
        return row;
      }).toList(),
      'tombstones': _tombstones.map((row) => Map<String, dynamic>.from(row)).toList(),
    },
    preferences: {'theme_mode': themeMode.name},
  );

  Future<void> exportBackup() async {
    final document = _backupDocument();
    await _backupFiles.shareExport(_backupService.encode(document));
  }

  Future<void> importAndLinkBackup() async {
    final source = await _backupFiles.pickContent();
    if (source == null) return;
    _backupService.decode(source);
    await _mergeBackupSource(source, writeBack: false);
    await _backupFiles.linkContent(_backupService.encode(_backupDocument()));
    _linkedBackupPath = await _backupFiles.linkedPath;
    notifyListeners();
  }

  Future<void> syncLinkedBackup() async {
    final source = await _backupFiles.readLinked();
    if (source == null) {
      throw const FormatException('O backup vinculado não está disponível. Importe o arquivo novamente.');
    }
    await _mergeBackupSource(source, writeBack: true);
  }

  Future<void> _mergeBackupSource(String source, {required bool writeBack}) async {
    final remote = _backupService.decode(source);
    final merged = _backupService.mergeDocuments(local: _backupDocument(), remote: remote);
    final mediaRows = (merged['media_items'] as List).cast<Map<String, dynamic>>();
    final listRows = (merged['user_lists'] as List).cast<Map<String, dynamic>>();
    final tombstones = (merged['tombstones'] as List).cast<Map<String, dynamic>>();
    final now = DateTime.now().toUtc();
    final restored = mediaRows.map((row) => MediaItem.fromJson({
      ...row,
      'created_at': row['created_at'] ?? now.toIso8601String(),
      'updated_at': row['updated_at'] ?? now.toIso8601String(),
    })).toList();
    _items
      ..clear()
      ..addAll(restored);
    _userLists
      ..clear()
      ..addAll(listRows.map((row) => Map<String, dynamic>.from(row)));
    _tombstones
      ..clear()
      ..addAll(tombstones.map((row) => Map<String, dynamic>.from(row)));
    await _dataStore.saveItems(_items);
    await _dataStore.saveLists(_userLists);
    await _saveTombstones();
    notifyListeners();
    if (writeBack) await _backupFiles.writeLinked(_backupService.encode(merged));
  }

  @override
  void dispose() {
    unawaited(_writeQueue);
    super.dispose();
  }
}
