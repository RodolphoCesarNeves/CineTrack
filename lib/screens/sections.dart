import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../models/media_item.dart';
import '../providers/app_state.dart';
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
      ...state.series.map((item) => MediaTile(
        title: item.title,
        subtitle: '${item.watchedEpisodes}/${item.totalEpisodes} episódios assistidos',
        progress: item.progress,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: item.isFavorite ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
            onPressed: () => state.toggleFavorite(item.id),
            icon: Icon(item.isFavorite ? Icons.favorite : Icons.favorite_border, color: item.isFavorite ? Colors.pinkAccent : null),
          ),
          IconButton(
            tooltip: 'Marcar próximo episódio como assistido',
            onPressed: item.watchedEpisodes >= item.totalEpisodes ? null : () => state.markNextEpisode(item.id),
            icon: const Icon(Icons.check_circle_outline, color: AppTheme.green),
          ),
        ]),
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

class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const _SectionTitle('Explorar'),
    TextField(decoration: InputDecoration(
      hintText: 'Buscar séries e filmes', prefixIcon: const Icon(Icons.search), filled: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
    const SizedBox(height: 24),
    const _SectionTitle('Em alta'),
    const Text('Configure uma chave TMDB para carregar tendências e recomendações.'),
  ]);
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
      const ListTile(leading: Icon(Icons.settings_outlined), title: Text('Configurações e APIs')),
      const ListTile(leading: Icon(Icons.sync), title: Text('Backup e sincronização JSON')),
    ],
  ));
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 14),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)));
}
