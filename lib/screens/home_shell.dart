import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';
import 'sections.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});
  static const _pages = [WatchScreen(), MoviesScreen(), DiscoverScreen(), ListsScreen(), ProfileScreen()];

  @override
  Widget build(BuildContext context) => Consumer<AppState>(builder: (context, state, _) => Scaffold(
    extendBody: true,
    body: SafeArea(child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, .025), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(state.selectedTab), child: _pages[state.selectedTab]),
    )),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .96),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: .18)),
          boxShadow: [
            BoxShadow(color: Theme.of(context).colorScheme.primary.withValues(alpha: .16), blurRadius: 24, offset: const Offset(0, 8)),
            const BoxShadow(color: Colors.black26, blurRadius: 14, offset: Offset(0, 5)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: NavigationBar(
          height: 68,
          elevation: 0,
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
      ),
    ),
  ));
}

class MediaTile extends StatelessWidget {
  const MediaTile({super.key, required this.title, required this.subtitle, this.posterUrl, this.progress, this.onTap, this.trailing});
  final String title, subtitle;
  final String? posterUrl;
  final double? progress;
  final VoidCallback? onTap;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: ListTile(
        leading: ClipRRect(borderRadius: BorderRadius.circular(9), child: SizedBox(width: 54, height: 78,
          child: posterUrl == null || posterUrl!.isEmpty
            ? Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Theme.of(context).colorScheme.primary.withValues(alpha: .3), AppTheme.yellow.withValues(alpha: .12)])), child: Icon(Icons.movie_creation_outlined, color: Theme.of(context).colorScheme.primary))
            : Image.network(posterUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Colors.black26, child: const Icon(Icons.broken_image_outlined))))),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(subtitle),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, color: Theme.of(context).colorScheme.primary, backgroundColor: Colors.white12, minHeight: 5)),
          ],
        ]),
        trailing: trailing ?? const Icon(Icons.chevron_right),
      ),
    ),
  );
}
