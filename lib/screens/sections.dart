import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../models/media_item.dart';
import '../providers/app_state.dart';
import '../services/library_statistics.dart';
import 'home_shell.dart';

class WatchScreen extends StatelessWidget {
  const WatchScreen({super.key});
  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('CineTrack', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
      const SizedBox(height: 20),
      const _SectionTitle('Próximos episódios'),
      ...state.series.map((item) => Card(
        child: ExpansionTile(
          key: ValueKey('series-${item.id}'),
          title: Text(item.title),
          subtitle: Text('${item.watchedEpisodes}/${item.totalEpisodes} episódios assistidos'),
          onExpansionChanged: (expanded) { if (expanded) state.loadSeasons(item.id); },
          children: [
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
                  icon: Icon(season.episodes.isNotEmpty && season.watchedCount == season.episodes.length
                    ? Icons.check_circle : Icons.done_all),
                  onPressed: season.episodes.isEmpty ? null : () => state.markSeasonWatched(
                    item.id, season.id, season.watchedCount != season.episodes.length),
                ),
                children: season.episodes.map((episode) => CheckboxListTile(
                  value: episode.isWatched,
                  title: Text('E${episode.number}: ${episode.name}'),
                  subtitle: episode.airDate == null ? null : Text(episode.airDate!),
                  onChanged: (_) => state.toggleEpisodeWatched(item.id, season.id, episode.id),
                )).toList(),
              )),
          ],
        ),
      )),
      const SizedBox(height: 16),
      const _SectionTitle('Não iniciadas'),
      if (state.series.every((item) => item.watchedEpisodes > 0))
        const Text('Suas séries não iniciadas aparecerão aqui.')
      else
        ...state.series.where((item) => item.watchedEpisodes == 0).map((item) => MediaTile(title: item.title, subtitle: 'Ainda não iniciada')),
    ],
  ));
}

class MoviesScreen extends StatelessWidget {
  const MoviesScreen({super.key});
  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const _SectionTitle('Filmes'),
      ...state.movies.map((item) => MediaTile(
        title: item.title,
        subtitle: '${item.year ?? 'Ano desconhecido'} • ${item.runtimeMinutes ?? 'Duração indisponível'} min',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: item.isFavorite ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
            onPressed: () => state.toggleFavorite(item.id),
            icon: Icon(item.isFavorite ? Icons.favorite : Icons.favorite_border, color: item.isFavorite ? Colors.pinkAccent : null),
          ),
          IconButton(
            tooltip: item.isWatched ? 'Desmarcar como assistido' : 'Marcar como assistido',
            onPressed: () => state.toggleMovieWatched(item.id),
            icon: Icon(item.isWatched ? Icons.check_circle : Icons.radio_button_unchecked,
              color: item.isWatched ? AppTheme.green : null),
          ),
        ]),
      )),
    ],
  ));
}

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    await context.read<AppState>().searchMedia(_controller.text);
  }

  void _showDetails(MediaItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title, style: Theme.of(sheetContext).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text('${item.type == MediaType.series ? 'Série' : 'Filme'} • ${item.year ?? 'Ano indisponível'}'),
              if (item.rating != null) ...[
                const SizedBox(height: 8),
                Text('Avaliação TMDB: ${item.rating!.toStringAsFixed(1)}/10'),
              ],
              const SizedBox(height: 16),
              Text(item.overview.isEmpty ? 'Sinopse indisponível.' : item.overview),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () async {
                  await context.read<AppState>().addMedia(item);
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Título adicionado à sua biblioteca.')),
                    );
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('Adicionar à biblioteca'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Consumer<AppState>(
    builder: (context, state, _) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _SectionTitle('Explorar'),
        TextField(
          controller: _controller,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            hintText: 'Buscar séries e filmes',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Pesquisar',
              onPressed: state.isSearching ? null : _search,
              icon: const Icon(Icons.arrow_forward),
            ),
            filled: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 20),
        if (state.isSearching)
          const Center(child: Padding(
            padding: EdgeInsets.all(28),
            child: CircularProgressIndicator(),
          ))
        else if (state.searchError != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                const Icon(Icons.search_off, size: 42),
                const SizedBox(height: 8),
                Text(state.searchError!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton.icon(onPressed: _search, icon: const Icon(Icons.refresh), label: const Text('Tentar novamente')),
              ],
            ),
          )
        else if (state.searchResults.isNotEmpty) ...[
          const _SectionTitle('Resultados'),
          ...state.searchResults.map((item) => MediaTile(
            title: item.title,
            subtitle: '${item.type == MediaType.series ? 'Série' : 'Filme'} • ${item.year ?? 'Ano indisponível'}${item.rating == null ? '' : ' • ${item.rating!.toStringAsFixed(1)}/10'}',
            onTap: () => _showDetails(item),
            trailing: IconButton(
              tooltip: 'Adicionar à biblioteca',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => state.addMedia(item),
            ),
          )),
        ] else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Text('Pesquise um filme ou uma série para encontrar títulos no catálogo.'),
          ),
      ],
    ),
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
            final selected = state.itemsInList(listId).map((item) => item.id).toSet();
            return Card(
              child: ExpansionTile(
                key: ValueKey(listId),
                leading: const Icon(Icons.folder_outlined),
                title: Text(list['name'] as String),
                subtitle: Text('${selected.length} títulos'),
                trailing: IconButton(
                  tooltip: 'Excluir lista',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => state.deleteList(listId),
                ),
                children: state.items.map((item) => CheckboxListTile(
                  dense: true,
                  value: selected.contains(item.id),
                  title: Text(item.title),
                  subtitle: Text(item.type == MediaType.series ? 'Série' : 'Filme'),
                  onChanged: (_) => state.toggleItemInList(listId, item.id),
                )).toList(),
              ),
            );
          }),
      ],
    ),
  );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  String _formatDuration(int minutes) {
    final hours = minutes ~/ 60;
    final remaining = minutes % 60;
    if (hours == 0) return '${remaining}min';
    if (remaining == 0) return '${hours}h';
    return '${hours}h ${remaining}min';
  }

  Widget _statCard(BuildContext context, String label, String value, IconData icon) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.secondary),
              const SizedBox(height: 10),
              Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) {
    final stats = LibraryStatistics.fromItems(state.items);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _SectionTitle('Seu perfil'),
        const _SectionTitle('Estatísticas da biblioteca'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.55,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          children: [
            _statCard(context, 'Títulos na biblioteca', '${stats.totalTitles}', Icons.video_library_outlined),
            _statCard(context, 'Filmes assistidos', '${stats.watchedMovies}/${stats.movieCount}', Icons.movie_outlined),
            _statCard(context, 'Séries concluídas', '${stats.completedSeries}/${stats.seriesCount}', Icons.tv_outlined),
            _statCard(context, 'Episódios assistidos', '${stats.watchedEpisodes}/${stats.totalEpisodes}', Icons.check_circle_outline),
            _statCard(context, 'Favoritos', '${stats.favoriteCount}', Icons.favorite_border),
            _statCard(
              context,
              'Tempo conhecido assistido',
              stats.titlesWithKnownRuntime == 0 ? 'Indisponível' : _formatDuration(stats.knownWatchedMinutes),
              Icons.schedule,
            ),
          ],
        ),
        if (stats.totalEpisodes > 0) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Progresso geral das séries', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: stats.episodeProgress),
                  const SizedBox(height: 6),
                  Text('${(stats.episodeProgress * 100).round()}% concluído'),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const _SectionTitle('Favoritos'),
        if (state.favorites.isEmpty)
          const Text('Você ainda não adicionou títulos aos favoritos.')
        else
          ...state.favorites.map((item) => MediaTile(
            title: item.title,
            subtitle: item.type == MediaType.series ? 'Série' : 'Filme',
            trailing: IconButton(
              tooltip: 'Remover dos favoritos',
              onPressed: () => state.toggleFavorite(item.id),
              icon: const Icon(Icons.favorite, color: Colors.pinkAccent),
            ),
          )),
        const SizedBox(height: 16),
        ListTile(leading: const Icon(Icons.palette_outlined), title: const Text('Alternar tema claro/escuro'),
          trailing: Switch(value: state.themeMode == ThemeMode.dark, onChanged: (_) => state.toggleTheme())),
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
    );
  });
}

Future<void> _showApiSettings(BuildContext context) async {
  final trakt = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Integrações de catálogo'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: trakt,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Trakt Client ID', helperText: 'Identificador público do app para a busca alternativa.'),
            ),
            const SizedBox(height: 8),
            const Text('A busca principal usa o Worker do CineTrack. A conexão da conta Trakt usará OAuth PKCE quando o callback do app estiver configurado.'),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () async {
            try {
              await context.read<AppState>().saveApiCredentials(
                traktClientId: trakt.text,
              );
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Chaves salvas com segurança.')),
                );
              }
            } catch (_) {
              if (dialogContext.mounted) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Não foi possível salvar as chaves.')),
                );
              }
            }
          },
          child: const Text('Salvar'),
        ),
      ],
    ),
  );
  trakt.dispose();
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
