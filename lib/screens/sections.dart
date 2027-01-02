import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_theme.dart';
import '../models/media_item.dart';
import '../providers/app_state.dart';

class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key});

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  String _statusFilter = 'Todos';
  final Set<String> _metadataRequested = {};

  void _loadMissingMetadata(AppState state, List<MediaItem> series) {
    for (final item in series) {
      if (!item.id.startsWith('tmdb:') || !_metadataRequested.add(item.id)) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) state.loadMediaMetadata(item.id);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) {
    final orderedSeries = [...state.trackedSeries]
      ..sort((a, b) {
        final byStatus = _seriesTrackingPriority(a).compareTo(_seriesTrackingPriority(b));
        if (byStatus != 0) return byStatus;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    _loadMissingMetadata(state, orderedSeries);
    final filteredSeries = _statusFilter == 'Todos'
        ? orderedSeries
        : orderedSeries.where((item) => _seriesTrackingFilterLabel(item) == _statusFilter).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        const Text('TV Shows', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text('Suas séries acompanhadas aparecem aqui.'),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: _statusFilter,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Filtrar por status',
            prefixIcon: Icon(Icons.filter_list),
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: const [
            DropdownMenuItem(value: 'Todos', child: Text('Todos os status')),
            DropdownMenuItem(value: 'Ainda não iniciado', child: Text('Ainda não iniciadas')),
            DropdownMenuItem(value: 'Pendente', child: Text('Pendentes')),
            DropdownMenuItem(value: 'Finalizado', child: Text('Finalizadas')),
          ],
          menuMaxHeight: 280,
          alignment: AlignmentDirectional.centerStart,
          onChanged: (value) => setState(() => _statusFilter = value ?? 'Todos'),
        ),
        const SizedBox(height: 16),
        const _SectionTitle('Próximos episódios'),
        if (orderedSeries.isEmpty)
          const Text('Inicie uma série em “Não iniciadas” para acompanhar os próximos episódios.')
        else if (filteredSeries.isEmpty)
          const Text('Nenhuma série encontrada com esse status.')
        else
          ...filteredSeries.map((item) => Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: ValueKey('series-${item.id}'),
              leading: item.posterUrl == null
                ? const Icon(Icons.tv_outlined, size: 42)
                : ClipRRect(borderRadius: BorderRadius.circular(7), child: Image.network(
                    item.posterUrl!, width: 48, height: 68, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(width: 48, child: Icon(Icons.broken_image_outlined)),
                  )),
              title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${item.watchedEpisodes}/${item.totalEpisodes} episódios assistidos • ${item.year ?? 'Ano indisponível'}'),
                if (_isEndedSeries(item))
                  Text(_seriesStatusText(item),
                    style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                if (!_isEndedSeries(item) && !_isWaitingForNewEpisodes(item))
                  const Text('SÉRIE EM ANDAMENTO',
                    style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                if (_isWaitingForNewEpisodes(item))
                  const Text('AGUARDANDO MAIS EPISÓDIOS',
                    style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, size: 10, color: _seriesTrackingStatusColor(item)),
                  const SizedBox(width: 6),
                  Text(_seriesTrackingStatus(item),
                    style: TextStyle(color: _seriesTrackingStatusColor(item), fontWeight: FontWeight.w600)),
                ]),
                if (item.rating != null) _catalogueRating(item.rating!),
                if (item.genreIds.isNotEmpty)
                  _genreTags(item.genreIds),
                _certificationBadge(item.certification),
                _providerBadges(item),
              ]),
              onExpansionChanged: (expanded) { if (expanded) { state.loadMediaMetadata(item.id); state.loadSeasons(item.id); } },
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(spacing: 2, children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: item.seasons.isEmpty
                        ? null
                        : () => state.markSeriesWatched(item.id, true),
                      icon: const Icon(Icons.done_all, size: 18),
                      label: const Text('Marcar como assistida'),
                    ),
                    ...List.generate(5, (index) => IconButton(
                      tooltip: 'Avaliar com ${index + 1} estrelas',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => state.rateMedia(item.id, index + 1),
                      icon: Icon(index < (item.personalRating ?? 0) ? Icons.star : Icons.star_border,
                        color: Colors.amber),
                    )),
                    IconButton(
                      tooltip: item.isFavorite ? 'Remover favorito' : 'Favoritar',
                      onPressed: () => state.toggleFavorite(item.id),
                      icon: Icon(item.isFavorite ? Icons.favorite : Icons.favorite_border,
                        color: item.isFavorite ? Colors.pinkAccent : null),
                    ),
                    IconButton(
                      tooltip: 'Adicionar a uma lista',
                      onPressed: () async {
                        if (state.userLists.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Crie uma lista na aba Listas primeiro.')),
                          );
                          return;
                        }
                        final selected = await showDialog<String>(
                          context: context,
                          builder: (dialogContext) => SimpleDialog(
                            title: const Text('Adicionar a uma lista'),
                            children: state.userLists.map((list) => SimpleDialogOption(
                              onPressed: () => Navigator.pop(dialogContext, list['id'] as String),
                              child: Text(list['name'] as String),
                            )).toList(),
                          ),
                        );
                        if (selected != null &&
                            !state.itemsInList(selected).any((entry) => entry.id == item.id)) {
                          await state.toggleItemInList(selected, item.id);
                        }
                      },
                      icon: const Icon(Icons.playlist_add),
                    ),
                    IconButton(
                      tooltip: 'Compartilhar',
                      onPressed: () => _shareMedia(context, item),
                      icon: const Icon(Icons.share_outlined),
                    ),
                    IconButton(
                      tooltip: 'Parar de acompanhar',
                      onPressed: () => state.toggleSeriesTracking(item.id),
                      icon: const Icon(Icons.bookmark, color: Colors.pinkAccent),
                    ),
                  ]),
                ),
                if (item.overview.isNotEmpty)
                  Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(item.overview)),
                if (state.isLoadingSeasons(item.id))
                  const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())
                else if (item.seasons.isEmpty)
                  const ListTile(title: Text('Temporadas indisponíveis. Verifique a conexão com o catálogo.'))
                else
                  ...item.seasons.map((season) => ExpansionTile(
                    title: Text(season.name),
                    subtitle: Text('${season.watchedCount}/${season.episodes.length} episódios assistidos'),
                    trailing: IconButton(
                      tooltip: 'Alternar temporada completa',
                      icon: Icon(
                        season.episodes.where((episode) => episode.isReleased).isNotEmpty &&
                        season.episodes.where((episode) => episode.isReleased).every((episode) => episode.isWatched)
                          ? Icons.check_circle : Icons.done_all,
                      ),
                      onPressed: !season.episodes.any((episode) => episode.isReleased)
                        ? null
                        : () => state.markSeasonWatched(item.id, season.id,
                          season.episodes.where((episode) => episode.isReleased).any((episode) => !episode.isWatched)),
                    ),
                    children: season.episodes.map((episode) => CheckboxListTile(
                      value: episode.isWatched,
                      secondary: episode.stillUrl == null ? const Icon(Icons.play_circle_outline) :
                        ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.network(
                          episode.stillUrl!, width: 76, height: 48, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(Icons.movie_outlined),
                        )),
                      title: Text('E${episode.number}: ${episode.name}'),
                      subtitle: Text([
                        if (episode.airDate != null) 'Lançamento: ${episode.airDate}',
                        if (episode.overview.isNotEmpty) episode.overview,
                        if (!episode.isReleased) 'Ainda não lançado',
                      ].join(' • ')),
                      onChanged: episode.isReleased ? (_) => state.toggleEpisodeWatched(item.id, season.id, episode.id) : null,
                    )).toList(),
                  )),
              ],
            ),
          )),

      ],
    );
  });
}

class MoviesScreen extends StatelessWidget {
  const MoviesScreen({super.key});

  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) {
    final movies = [...state.movies]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        const _SectionTitle('Filmes'),
        if (movies.isEmpty) const Text('Seus filmes adicionados aparecerão aqui.'),
        ...movies.map((item) => Card(
          clipBehavior: Clip.antiAlias,
          margin: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            onTap: () => _showLibraryMediaDetails(context, item),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(
                  width: 82, height: 120,
                  child: item.posterUrl == null
                    ? const ColoredBox(color: Colors.black26, child: Icon(Icons.movie, size: 36))
                    : Image.network(item.posterUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black26, child: Icon(Icons.broken_image))),
                )),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  Text('${item.year ?? 'Ano indisponível'} • ${item.runtimeMinutes == null ? 'Duração indisponível' : '${item.runtimeMinutes} min'}'),
                  if (item.rating != null) _catalogueRating(item.rating!),
                  _certificationBadge(item.certification),
                  if (item.genreIds.isNotEmpty) _genreTags(item.genreIds),
                  _providerBadges(item),
                  const SizedBox(height: 5),
                  Text(item.overview.isEmpty ? 'Sinopse indisponível.' : item.overview, maxLines: 3, overflow: TextOverflow.ellipsis),
                  Wrap(children: [
                    IconButton(tooltip: item.isFavorite ? 'Remover favorito' : 'Favoritar',
                      onPressed: () => state.toggleFavorite(item.id),
                      icon: Icon(item.isFavorite ? Icons.favorite : Icons.favorite_border, color: item.isFavorite ? Colors.pinkAccent : null)),
                    IconButton(tooltip: item.isWatched ? 'Desmarcar como assistido' : 'Marcar como assistido',
                      onPressed: () => state.toggleMovieWatched(item.id),
                      icon: Icon(item.isWatched ? Icons.check_circle : Icons.radio_button_unchecked,
                        color: item.isWatched ? AppTheme.green : null)),
                    IconButton(tooltip: 'Compartilhar', onPressed: () => _shareMedia(context, item),
                      icon: const Icon(Icons.share_outlined)),
                  ]),
                ])),
              ]),
            ),
          ),
        )),
      ],
    );
  });
}

Future<void> _showLibraryMediaDetails(BuildContext context, MediaItem item) async {
  await context.read<AppState>().loadMediaMetadata(item.id);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context, isScrollControlled: true, useSafeArea: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false, initialChildSize: .88, minChildSize: .55, maxChildSize: .96,
      builder: (context, controller) => Consumer<AppState>(builder: (context, state, _) {
        final saved = state.items.firstWhere((entry) => entry.id == item.id);
        return ListView(controller: controller, padding: const EdgeInsets.fromLTRB(18, 8, 18, 28), children: [
          Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.grey, borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(
              width: 112, height: 168,
              child: saved.posterUrl == null ? const ColoredBox(color: Colors.black26, child: Icon(Icons.movie, size: 42))
                : Image.network(saved.posterUrl!, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black26, child: Icon(Icons.broken_image))),
            )),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(saved.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              Text('${saved.type == MediaType.series ? 'Série' : 'Filme'} • ${saved.year ?? 'Ano indisponível'}'),
              if (saved.type == MediaType.series && saved.status != null)
                Text(_seriesStatusText(saved),
                  style: TextStyle(color: _seriesStatusColor(saved), fontWeight: FontWeight.bold)),
              if (saved.type == MediaType.series && saved.endYear != null)
                Text('Ano de encerramento: ${saved.endYear}'),
              if (saved.rating != null) _catalogueRating(saved.rating!),
              _certificationBadge(saved.certification),
              if (saved.genreIds.isNotEmpty) _genreTags(saved.genreIds),
              _providerBadges(saved),
              Wrap(children: [
                IconButton(tooltip: saved.isFavorite ? 'Remover favorito' : 'Favoritar',
                  onPressed: () => state.toggleFavorite(saved.id),
                  icon: Icon(saved.isFavorite ? Icons.favorite : Icons.favorite_border, color: saved.isFavorite ? Colors.pinkAccent : null)),
                if (saved.type == MediaType.series)
                  IconButton(
                    tooltip: saved.isTracked ? 'Parar de acompanhar' : 'Acompanhar série',
                    onPressed: () => state.toggleSeriesTracking(saved.id),
                    icon: Icon(saved.isTracked ? Icons.bookmark : Icons.bookmark_border,
                      color: saved.isTracked ? Colors.pinkAccent : null),
                  )
                else
                  IconButton(tooltip: saved.isWatchlisted ? 'Remover de assistir depois' : 'Assistir depois',
                    onPressed: () => state.toggleWatchlist(saved.id),
                    icon: Icon(saved.isWatchlisted ? Icons.bookmark : Icons.bookmark_border)),
                IconButton(tooltip: 'Compartilhar', onPressed: () => _shareMedia(context, saved),
                  icon: const Icon(Icons.share_outlined)),
              ]),
            ])),
          ]),
          const SizedBox(height: 18),
          DefaultTabController(length: saved.type == MediaType.series ? 2 : 1, child: Column(children: [
            TabBar(tabs: [const Tab(text: 'Sobre'), if (saved.type == MediaType.series) const Tab(text: 'Episódios')]),
            SizedBox(height: saved.type == MediaType.series ? 460 : 320, child: TabBarView(children: [
              ListView(padding: const EdgeInsets.only(top: 14), children: [
                const Text('Sinopse', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(saved.overview.isEmpty ? 'Sinopse indisponível.' : saved.overview),
                const SizedBox(height: 12),
                if (saved.genreIds.isNotEmpty) _genreTags(saved.genreIds),
                if (saved.rating != null) ...[const SizedBox(height: 10), _catalogueRating(saved.rating!)],
                const SizedBox(height: 12),
                const Text('Sua avaliação'),
                Wrap(children: List.generate(5, (index) => IconButton(
                  onPressed: () => state.rateMedia(saved.id, index + 1),
                  icon: Icon(index < (saved.personalRating ?? 0) ? Icons.star : Icons.star_border, color: Colors.amber),
                ))),
                Text(saved.personalRating == null ? 'Ainda não avaliado' : '${saved.personalRating}/5 estrelas'),
              ]),
              if (saved.type == MediaType.series) ListView(children: [
                if (state.isLoadingSeasons(saved.id)) const Center(child: CircularProgressIndicator())
                else if (saved.seasons.isEmpty) OutlinedButton.icon(
                  onPressed: () => state.loadSeasons(saved.id), icon: const Icon(Icons.refresh),
                  label: const Text('Carregar temporadas e episódios'))
                else ...saved.seasons.map((season) => ExpansionTile(
                  title: Text(season.name),
                  subtitle: Text('${season.watchedCount}/${season.episodes.length} episódios assistidos'),
                  children: season.episodes.map((episode) => CheckboxListTile(
                    value: episode.isWatched, title: Text('E${episode.number}: ${episode.name}'),
                    subtitle: Text(episode.airDate ?? 'Data de lançamento indisponível'),
                    onChanged: episode.isReleased ? (_) => state.toggleEpisodeWatched(saved.id, season.id, episode.id) : null,
                  )).toList(),
                )),
              ]),
            ])),
          ])),
        ]);
      }),
    ),
  );
}

int _seriesTrackingPriority(MediaItem item) {
  switch (_seriesTrackingFilterLabel(item)) {
    case 'Ainda não iniciado':
      return 0;
    case 'Pendente':
      return 1;
    case 'Finalizado':
      return 2;
    default:
      return 1;
  }
}

String _seriesTrackingFilterLabel(MediaItem item) {
  final status = _seriesTrackingStatus(item);
  if (status.contains('Ainda não iniciado')) return 'Ainda não iniciado';
  if (status.contains('Finalizado')) return 'Finalizado';
  return 'Pendente';
}

bool _isEndedSeries(MediaItem item) =>
    const {'ended', 'canceled', 'cancelled'}
        .contains(item.status?.toLowerCase());

bool _isWaitingForNewEpisodes(MediaItem item) {
  final released = item.seasons.expand((season) => season.episodes)
      .where((episode) => episode.isReleased).toList();
  final watched = released.where((episode) => episode.isWatched).length;
  final ongoing = const {'returning series', 'in production', 'planned'}
      .contains(item.status?.toLowerCase());
  return ongoing && released.isNotEmpty && watched == released.length;
}

String _seriesTrackingStatus(MediaItem item) {
  final released = item.seasons.expand((season) => season.episodes)
      .where((episode) => episode.isReleased).toList();
  final watched = released.where((episode) => episode.isWatched).length;
  final started = item.isStarted || watched > 0;
  final ended = const {'ended', 'canceled', 'cancelled'}
      .contains(item.status?.toLowerCase());
  if (!started && watched == 0) return '🟠 Ainda não iniciado';
  if (released.isNotEmpty && watched == released.length && ended) {
    return 'Finalizado';
  }
  return '🟡 Pendente';
}

Color _seriesTrackingStatusColor(MediaItem item) {
  final status = _seriesTrackingStatus(item);
  if (status.contains('Ainda não iniciado')) return Colors.orange;
  if (status.contains('Finalizado')) return Colors.green;
  return Colors.amber;
}

Color _seriesStatusColor(MediaItem item) {
  final status = item.status?.toLowerCase();
  if (status == 'ended' || status == 'canceled' || status == 'cancelled') {
    return Colors.redAccent;
  }
  if (status == 'returning series' || status == 'in production' || status == 'planned') {
    return Colors.green;
  }
  return Colors.amber;
}

String _seriesStatusText(MediaItem item) {
  final status = item.status?.toLowerCase();
  if (status == 'ended' || status == 'canceled' || status == 'cancelled') {
    return 'SÉRIE ENCERRADA${item.endYear != null ? ' • ${item.endYear}' : ''}';
  }
  if (status == 'returning series' || status == 'in production' || status == 'planned') {
    return 'SÉRIE EM ANDAMENTO';
  }
  return 'STATUS INDISPONÍVEL';
}

Widget _catalogueRating(double rating) {
  final color = rating >= 9 ? Colors.green : rating >= 8 ? Colors.blue :
    rating >= 7 ? Colors.amber : rating >= 6 ? Colors.orange : Colors.red;
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('Nota TMDB: ${rating.toStringAsFixed(1)}/10',
      style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    const SizedBox(height: 4),
    SizedBox(width: 190, child: Row(children: [
      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(
        value: (rating / 10).clamp(0, 1), minHeight: 7, backgroundColor: Colors.white12,
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ))),
      const SizedBox(width: 8),
      Text('${(rating * 10).round()}%', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
    ])),
  ]);
}

Widget _certificationBadge(String? value) {
  final normalized = value?.trim().toUpperCase() ?? '';
  if (normalized.isEmpty) {
    return const Text('Classificação indicativa não informada',
      style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600));
  }
  final color = switch (normalized) {
    'L' || 'G' || 'TV-G' => Colors.green,
    '10' || 'PG' || 'TV-PG' => Colors.blue,
    '12' || 'PG-13' || 'TV-14' => Colors.yellow,
    '14' => Colors.orange,
    '16' => Colors.deepOrange,
    '18' || 'R' || 'NC-17' || 'TV-MA' => Colors.red,
    _ => Colors.grey,
  };
  return Container(margin: const EdgeInsets.only(top: 5),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
    child: Text(normalized == 'L' ? 'LIVRE' : normalized,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)));
}

Widget _providerBadges(MediaItem item) {
  if (item.providerNames.isEmpty) {
    return const Padding(
      padding: EdgeInsets.only(top: 5),
      child: Text('Disponibilidade no Brasil não informada pelo TMDB',
        style: TextStyle(color: Colors.grey, fontSize: 12)),
    );
  }
  return Padding(padding: const EdgeInsets.only(top: 6), child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Onde assistir no Brasil', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Wrap(
    spacing: 6, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      ...List.generate(item.providerNames.length, (index) {
        final name = item.providerNames[index];
        final logo = index < item.providerLogoUrls.length ? item.providerLogoUrls[index] : null;
        return Tooltip(message: name, child: logo == null || logo.isEmpty
          ? Chip(label: Text(name), visualDensity: VisualDensity.compact)
          : ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.network(
              logo, width: 28, height: 28, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Chip(label: Text(name), visualDensity: VisualDensity.compact),
            )));
      }),
      ]),
      const SizedBox(height: 3),
      const Text('Disponibilidade: TMDB / JustWatch',
        style: TextStyle(fontSize: 10, color: Colors.grey)),
    ],
  ));
}

String _genreNameShared(int id) {
  // IDs oficiais TMDB para filmes e séries; IDs diferentes podem representar
  // o mesmo gênero entre os catálogos de cinema e televisão.
  const names = <int, String>{
    28: 'Ação', 10759: 'Ação', 12: 'Aventura', 16: 'Animação',
    35: 'Comédia', 80: 'Crime', 99: 'Documentário', 18: 'Drama',
    10751: 'Família', 10762: 'Família', 14: 'Fantasia',
    878: 'Ficção científica', 10765: 'Ficção científica',
    9648: 'Mistério', 10749: 'Romance', 53: 'Thriller',
    27: 'Terror', 37: 'Faroeste', 36: 'História',
    10752: 'Guerra', 10768: 'Guerra', 10763: 'Investigação',
    10764: 'Reality', 10766: 'Drama', 10767: 'Talk show',
    10770: 'Filme para TV', 10402: 'Música',
  };
  return names[id] ?? 'Gênero não mapeado';
}

Color _genreColor(int id) => switch (id) {
  27 => const Color(0xFFE53955),       // Terror
  80 => const Color(0xFF9C315B),       // Crime
  28 || 10759 => const Color(0xFFFF7A30), // Ação
  12 => const Color(0xFFD99A28),       // Aventura
  53 => const Color(0xFF4169E1),       // Thriller
  9648 => const Color(0xFF6750A4),     // Mistério
  878 || 10765 => const Color(0xFF00AFC1), // Ficção científica
  14 => const Color(0xFF9B59B6),       // Fantasia
  10749 => const Color(0xFFE56AA6),    // Romance
  35 => const Color(0xFFF2C230),       // Comédia
  18 || 10766 => const Color(0xFF9A725B), // Drama
  16 => const Color(0xFF20A88A),       // Animação
  99 => const Color(0xFF6886A5),       // Documentário
  10751 || 10762 => const Color(0xFF43A66D), // Família
  37 => const Color(0xFFB87942),       // Faroeste
  36 => const Color(0xFF8D6E63),       // História
  10752 || 10768 => const Color(0xFF596B8A), // Guerra
  10763 => const Color(0xFF26A69A),    // Investigação / notícias
  10402 => const Color(0xFFB45FC5),    // Música
  10764 => const Color(0xFF7D9B50),
  10767 => const Color(0xFF4E9AA8),
  10770 => const Color(0xFF8A8F98),
  _ => const Color(0xFF68758A),
};

Widget _genreTags(List<int> ids, {int maxItems = 8}) {
  if (ids.isEmpty) return const SizedBox.shrink();
  return Wrap(
    spacing: 6,
    runSpacing: 5,
    children: ids.take(maxItems).map((id) {
      final color = _genreColor(id);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          border: Border.all(color: color.withValues(alpha: 0.75)),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(_genreNameShared(id),
          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
    }).toList(),
  );
}

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _controller = TextEditingController();
  String _type = 'multi';
  int? _year;
  int? _genreId;
  String _certification = 'Todos';
  String _sort = 'popular';

  static const _genres = <String, int?>{
    'Todos': null,
    'Ação': 28,
    'Aventura': 12,
    'Animação': 16,
    'Comédia': 35,
    'Crime': 80,
    'Documentário': 99,
    'Drama': 18,
    'Família': 10751,
    'Fantasia': 14,
    'Ficção científica': 878,
    'Mistério': 9648,
    'Romance': 10749,
    'Thriller': 53,
    'Faroeste': 37,
    'História': 36,
    'Guerra': 10752,
    'Investigação': 10763,
    'Terror': 27,
  };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters => _year != null || _genreId != null || _certification != 'Todos' || _sort == 'rating';
  bool get _hasSearchTerm => _controller.text.trim().isNotEmpty;
  bool get _canSearch => _hasSearchTerm || _year != null;

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    if (!_canSearch) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um título ou selecione um ano para habilitar os demais filtros.')),
      );
      return;
    }
    await context.read<AppState>().searchMedia(
      _controller.text,
      type: _type,
      year: _year,
      genreId: _genreId,
      certification: _certification == 'Todos' ? null : _certification,
      sortBy: _sort,
    );
  }

  Future<void> _ensureInLibrary(MediaItem item) async {
    final state = context.read<AppState>();
    if (!state.items.any((entry) => entry.id == item.id)) {
      await state.addMedia(item);
    }
  }

  Future<void> _toggleFavorite(MediaItem item) async {
    final state = context.read<AppState>();
    await _ensureInLibrary(item);
    final saved = state.items.firstWhere((entry) => entry.id == item.id);
    await state.toggleFavorite(saved.id);
  }

  Future<void> _addToList(MediaItem item) async {
    final state = context.read<AppState>();
    await _ensureInLibrary(item);
    if (!mounted) return;
    if (state.userLists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Crie uma lista na aba Listas antes de adicionar títulos.')),
      );
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Adicionar a uma lista'),
        children: state.userLists.map((list) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, list['id'] as String),
          child: Text(list['name'] as String),
        )).toList(),
      ),
    );
    if (selected != null) {
      final ids = state.itemsInList(selected).map((entry) => entry.id).toSet();
      if (!ids.contains(item.id)) await state.toggleItemInList(selected, item.id);
    }
  }

  Future<void> _showDetails(MediaItem item) async {
    await _ensureInLibrary(item);
    if (!mounted) return;
    await _showLibraryMediaDetails(context, item);
  }

  List<MediaItem> _sorted(List<MediaItem> items) {
    final result = [...items];
    if (_sort == 'title') {
      result.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (_sort == 'rating') {
      result.sort((a, b) => (b.rating ?? -1).compareTo(a.rating ?? -1));
    } else if (_sort == 'newest') {
      result.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
    }
    return result;
  }

  Widget _filter<T>({
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) => SizedBox(
    width: 148,
    child: DropdownButtonFormField<T>(
      value: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
      items: items,
      onChanged: onChanged,
    ),
  );

  @override
  Widget build(BuildContext context) => Consumer<AppState>(
    builder: (context, state, _) {
      final results = _sorted(state.searchResults);
      return ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(children: [
            const Expanded(child: _SectionTitle('Explorar')),
            Text('${results.length} resultados', style: Theme.of(context).textTheme.bodySmall),
          ]),
          TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'Buscar filmes e séries',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Pesquisar',
                onPressed: state.isSearching || !_canSearch ? null : _search,
                icon: const Icon(Icons.search),
              ),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _filter<String>(
              label: 'Tipo',
              value: _type,
              items: const [
                DropdownMenuItem(value: 'multi', child: Text('Todos')),
                DropdownMenuItem(value: 'movie', child: Text('Filmes')),
                DropdownMenuItem(value: 'tv', child: Text('Séries')),
              ],
              onChanged: (value) { setState(() => _type = value ?? 'multi'); if (_canSearch) _search(); },
            ),
            _filter<int?>(
              label: 'Ano',
              value: _year,
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Todos')),
                ...List.generate(DateTime.now().year - 1949, (i) => DateTime.now().year - i)
                  .map((year) => DropdownMenuItem<int?>(value: year, child: Text('$year'))),
              ],
              onChanged: (value) { setState(() => _year = value); if (_canSearch) _search(); },
            ),
            _filter<int?>(
              label: 'Gênero',
              value: _genreId,
              items: _genres.entries.map((entry) => DropdownMenuItem<int?>(value: entry.value, child: Text(entry.key))).toList(),
              onChanged: (value) { setState(() => _genreId = value); if (_canSearch) _search(); },
            ),
            _filter<String>(
              label: 'Classificação',
              value: _certification,
              items: const ['Todos', 'L', '10', '12', '14', '16', '18']
                .map((value) => DropdownMenuItem(value: value, child: Text(value == 'Todos' ? value : value == 'L' ? 'Livre' : '$value anos'))
                ).toList(),
              onChanged: (value) { setState(() => _certification = value ?? 'Todos'); if (_canSearch) _search(); },
            ),
            _filter<String>(
              label: 'Ordenar',
              value: _sort,
              items: const [
                DropdownMenuItem(value: 'popular', child: Text('Popularidade')),
                DropdownMenuItem(value: 'title', child: Text('Nome A–Z')),
                DropdownMenuItem(value: 'rating', child: Text('Mais bem avaliados')),
                DropdownMenuItem(value: 'newest', child: Text('Mais recentes')),
              ],
              onChanged: (value) { setState(() => _sort = value ?? 'popular'); if (_canSearch) _search(); },
            ),
          ]),
          const SizedBox(height: 16),
          if (!_canSearch)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24, horizontal: 12),
              child: Text('Para pesquisar sem informar um título, selecione primeiro um ano. Depois você poderá combinar gênero, classificação e ordenação.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
            )
          else if (state.isSearching)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (state.searchError != null)
            Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(children: [
              const Icon(Icons.cloud_off_outlined, size: 44),
              const SizedBox(height: 8),
              Text(state.searchError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: _search, icon: const Icon(Icons.refresh), label: const Text('Tentar novamente')),
            ])))
          else if (results.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text('Informe um termo de busca ou selecione um filtro para encontrar filmes e séries.')))
          else
            LayoutBuilder(builder: (context, constraints) {
              final columns = (constraints.maxWidth / 145).floor().clamp(2, 6).toInt();
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: results.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 12,
                  childAspectRatio: .49,
                ),
                itemBuilder: (context, index) {
                  final item = results[index];
                  final matches = state.items.where((entry) => entry.id == item.id).toList(growable: false);
                  final saved = matches.isEmpty ? null : matches.first;
                  final displayItem = saved ?? item;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _showDetails(item),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Stack(children: [
                        Positioned.fill(child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: item.posterUrl == null
                            ? const ColoredBox(color: Colors.black26, child: Icon(Icons.movie, size: 44))
                            : Image.network(item.posterUrl!, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black26, child: Icon(Icons.broken_image))),
                        )),
                        Positioned(top: 2, right: 2, child: Row(children: [
                          IconButton.filledTonal(
                            visualDensity: VisualDensity.compact,
                            tooltip: saved?.isFavorite == true ? 'Remover favorito' : 'Favoritar',
                            onPressed: () => _toggleFavorite(item),
                            icon: Icon(saved?.isFavorite == true ? Icons.favorite : Icons.favorite_border, color: saved?.isFavorite == true ? Colors.pinkAccent : null),
                          ),
                          IconButton.filledTonal(
                            visualDensity: VisualDensity.compact,
                            tooltip: item.type == MediaType.series
                              ? (saved?.isTracked == true ? 'Parar de acompanhar' : 'Acompanhar série')
                              : (saved?.isWatchlisted == true ? 'Remover de assistir depois' : 'Assistir depois'),
                            onPressed: () async {
                              final state = context.read<AppState>();
                              await _ensureInLibrary(item);
                              if (item.type == MediaType.series) {
                                await state.toggleSeriesTracking(item.id);
                              } else {
                                await state.toggleWatchlist(item.id);
                              }
                            },
                            icon: Icon(item.type == MediaType.series
                              ? (saved?.isTracked == true ? Icons.bookmark : Icons.bookmark_border)
                              : (saved?.isWatchlisted == true ? Icons.bookmark : Icons.bookmark_border),
                              color: item.type == MediaType.series && saved?.isTracked == true ? Colors.pinkAccent : null),
                          ),
                          IconButton.filledTonal(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Adicionar a uma lista',
                            onPressed: () => _addToList(item),
                            icon: const Icon(Icons.playlist_add),
                          ),

                        ])),
                      ])),
                      const SizedBox(height: 5),
                      Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${item.year ?? 'Ano n/d'} • ${item.type == MediaType.series ? 'Série' : 'Filme'}',
                        style: Theme.of(context).textTheme.bodySmall, maxLines: 1),
                      if (displayItem.rating != null)
                        Text('TMDB ${displayItem.rating!.toStringAsFixed(1)} • ${(displayItem.rating! * 10).round()}%',
                          style: Theme.of(context).textTheme.bodySmall),
                      if (displayItem.certification != null)
                        Text('Classificação ${displayItem.certification}', style: Theme.of(context).textTheme.bodySmall),
                      if (displayItem.genreIds.isNotEmpty)
                        _genreTags(displayItem.genreIds, maxItems: 2),
                      if (displayItem.providerNames.isNotEmpty)
                        _providerBadges(displayItem),
                    ]),
                  );
                },
              );
            }),
        ],
      );
    },
  );
}

class ListsScreen extends StatelessWidget {
  const ListsScreen({super.key});

  Future<void> _createList(BuildContext context, AppState state) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Criar lista'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 50,
          decoration: const InputDecoration(labelText: 'Nome da lista'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: const Text('Criar')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      await state.createList(name);
    } on ArgumentError catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Consumer<AppState>(
    builder: (context, state, _) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Minhas listas')),
            FilledButton.icon(
              onPressed: () => _createList(context, state),
              icon: const Icon(Icons.add),
              label: const Text('Nova lista'),
            ),
          ],
        ),
        if (state.userLists.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                Icon(Icons.collections_bookmark_outlined, size: 54),
                SizedBox(height: 12),
                Text('Crie listas para organizar filmes e séries.'),
              ],
            ),
          )
        else
          ...state.userLists.map((list) {
            final listId = list['id'] as String;
            final selectedItems = state.itemsInList(listId);
            return Card(
              child: ExpansionTile(
                key: ValueKey(listId),
                leading: const Icon(Icons.folder_outlined),
                title: Text(list['name'] as String),
                subtitle: Text('${selectedItems.length} títulos'),
                trailing: IconButton(
                  tooltip: 'Excluir lista',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => state.deleteList(listId),
                ),
                children: [
                  if (selectedItems.isEmpty)
                    const ListTile(title: Text('Esta lista ainda não tem títulos.'))
                  else
                    ...selectedItems.map((item) => ListTile(
                      dense: true,
                      leading: item.posterUrl == null
                        ? const SizedBox(width: 48, height: 68, child: Icon(Icons.movie_outlined))
                        : ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.network(
                            item.posterUrl!, width: 48, height: 68, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox(width: 48, child: Icon(Icons.broken_image_outlined)),
                          )),
                      title: Text(item.title),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(item.type == MediaType.series ? 'Série' : 'Filme'),
                        if (item.rating != null) Text('TMDB ${item.rating!.toStringAsFixed(1)}/10 • ${(item.rating! * 10).round()}%'),
                        if (item.certification != null) Text('Classificação: ${item.certification}'),
                        if (item.genreIds.isNotEmpty) _genreTags(item.genreIds, maxItems: 3),
                      ]),
                      onTap: () => _showLibraryMediaDetails(context, item),
                      trailing: IconButton(
                        tooltip: 'Remover desta lista',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => state.toggleItemInList(listId, item.id),
                      ),
                    )),
                ],
              ),
            );
          }),
      ],
    ),
  );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const _SectionTitle('Seu perfil'),
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Estatísticas', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 14),
        Text('${state.watchedEpisodes} episódios assistidos'),
        Text('${state.watchedMovies} filmes assistidos'),
        Text('${state.favorites.length} títulos favoritos'),
      ]))),
      const SizedBox(height: 16),
      const _SectionTitle('Favoritos'),
      if (state.favorites.isEmpty)
        const Text('Você ainda não adicionou títulos aos favoritos.')
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: state.favorites.length,
            itemBuilder: (context, index) {
              final item = state.favorites[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: SizedBox(
                      width: 48, height: 68,
                      child: item.posterUrl == null
                        ? const ColoredBox(color: Colors.black26, child: Icon(Icons.movie_outlined))
                        : Image.network(item.posterUrl!, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const ColoredBox(
                              color: Colors.black26, child: Icon(Icons.broken_image_outlined))),
                    ),
                  ),
                  title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(item.type == MediaType.series ? 'Série' : 'Filme'),
                  trailing: IconButton(
                    tooltip: 'Remover dos favoritos',
                    onPressed: () => state.toggleFavorite(item.id),
                    icon: const Icon(Icons.favorite, color: Colors.pinkAccent),
                  ),
                ),
              );
            },
          ),
        ),
      const SizedBox(height: 16),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Aparência', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Tema escuro'),
          value: state.themeMode == ThemeMode.dark, onChanged: (_) => state.toggleTheme()),
        const SizedBox(height: 8),
        const Text('Cor de destaque'),
        const SizedBox(height: 10),
        Wrap(spacing: 12, children: [
          for (final color in const [0xFFE53935, 0xFFF5C518, 0xFF6750A4, 0xFF00897B, 0xFF1976D2, 0xFFEC407A])
            InkWell(onTap: () => state.setAccentColor(color), borderRadius: BorderRadius.circular(24),
              child: Container(width: 34, height: 34, decoration: BoxDecoration(
                color: Color(color), shape: BoxShape.circle,
                border: Border.all(color: state.accentColorValue == color ? Colors.white : Colors.transparent, width: 3),
              ), child: state.accentColorValue == color ? const Icon(Icons.check, color: Colors.white, size: 18) : null)),
        ]),
      ]))),
      ListTile(leading: const Icon(Icons.settings_outlined), title: const Text('Configurações e APIs'), onTap: () => _showApiSettings(context)),
      const SizedBox(height: 16),
      const _SectionTitle('Backup e sincronização'),
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('Exportar backup JSON'),
              subtitle: const Text('Compartilhar uma cópia dos dados atuais.'),
              onTap: () => _runBackupAction(context, (state) => state.exportBackup()),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.file_open_outlined),
              title: const Text('Importar e vincular arquivo'),
              subtitle: Text(state.linkedBackupPath == null
                ? 'Escolha um JSON para mesclar e manter vinculado.'
                : 'Arquivo vinculado: ${state.linkedBackupPath!.split('/').last}'),
              onTap: () => _runBackupAction(context, (state) => state.importAndLinkBackup()),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Sincronizar dados'),
              subtitle: const Text('Mesclar o SQLite e o backup vinculado nos dois sentidos.'),
              onTap: state.linkedBackupPath == null
                ? null
                : () => _runBackupAction(context, (state) => state.syncLinkedBackup()),
            ),
          ],
        ),
      ),
    ],
  ));
}

Future<void> _showApiSettings(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Catálogo conectado'),
      content: const Text(
        'O CineTrack consulta o catálogo TMDB pelo Worker seguro do aplicativo. '
        'As credenciais do provedor ficam no backend e não precisam ser preenchidas neste aparelho. '
        'Quando uma fonte alternativa estiver habilitada no servidor, ela será utilizada automaticamente.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Entendi'),
        ),
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 14),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)));
}

Future<void> _runBackupAction(
  BuildContext context,
  Future<void> Function(AppState state) action,
) async {
  try {
    await action(context.read<AppState>());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Operação de backup concluída.')),
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Falha no backup: $error')),
    );
  }
}

Future<void> _shareMedia(BuildContext context, MediaItem item) async {
  final kind = item.type == MediaType.series ? 'tv' : 'movie';
  final id = item.id.startsWith('tmdb:') ? item.id.substring(5) : item.id.split(':').last;
  final url = Uri.https('www.themoviedb.org', '/$kind/$id');
  await Share.share('Confira ${item.title} no CineTrack: $url', subject: item.title);
}
