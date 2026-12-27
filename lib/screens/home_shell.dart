import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';
import 'sections.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});
  static const _pages = [WatchScreen(), MoviesScreen(), DiscoverScreen(), ListsScreen(), ProfileScreen()];
  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) => Scaffold(
    body: SafeArea(child: _pages[state.selectedTab]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: state.selectedTab,
      onDestinationSelected: state.selectTab,
      destinations: const [
        NavigationDestination(icon: Icon(Icons.tv_outlined), selectedIcon: Icon(Icons.tv), label: 'Assistir'),
        NavigationDestination(icon: Icon(Icons.movie_outlined), selectedIcon: Icon(Icons.movie), label: 'Filmes'),
        NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Explorar'),
        NavigationDestination(icon: Icon(Icons.collections_bookmark_outlined), selectedIcon: Icon(Icons.collections_bookmark), label: 'Listas'),
        NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
      ],
    ),
  ));
}

class MediaTile extends StatelessWidget {
  const MediaTile({super.key, required this.title, required this.subtitle, this.progress, this.posterUrl, this.onTap, this.trailing});
  final String title, subtitle;
  final double? progress;
  final String? posterUrl;
  final VoidCallback? onTap;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    onTap: onTap,
    leading: Container(width: 48, height: 68,
      decoration: BoxDecoration(color: AppTheme.yellow.withValues(alpha: .18), borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: posterUrl == null || posterUrl!.isEmpty
        ? const Icon(Icons.local_movies_outlined, color: AppTheme.yellow)
        : CachedNetworkImage(imageUrl: posterUrl!, fit: BoxFit.cover,
            placeholder: (_, __) => const Icon(Icons.local_movies_outlined, color: AppTheme.yellow),
            errorWidget: (_, __, ___) => const Icon(Icons.local_movies_outlined, color: AppTheme.yellow))),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(subtitle),
      if (progress != null) ...[
        const SizedBox(height: 8),
        LinearProgressIndicator(value: progress, color: AppTheme.yellow, backgroundColor: Colors.white12),
      ],
    ]),
    trailing: trailing ?? const Icon(Icons.chevron_right),
  ));
}
