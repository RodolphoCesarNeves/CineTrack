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
      const _SectionTitle('Favoritos'),
      if (state.favorites.isEmpty)
        const Text('Seus filmes e séries favoritos aparecerão aqui.')
      else
        ...state.favorites.map((item) => MediaTile(
          title: item.title,
          subtitle: '${item.type == MediaType.series ? 'Série' : 'Filme'} • ${item.year ?? 'Ano indisponível'}',
          onTap: () => showModalBottomSheet<void>(
            context: context, isScrollControlled: true, useSafeArea: true,
            builder: (_) => _MediaDetailsSheet(item: item),
          ),
          trailing: IconButton(
            tooltip: 'Remover dos favoritos',
            onPressed: () => state.toggleFavorite(item.id),
            icon: const Icon(Icons.favorite, color: Colors.pinkAccent),
          ),
        )),
      const SizedBox(height: 20),
      const _SectionTitle('Próximos episódios'),
      ...state.series.map((item) => Card(
        child: ExpansionTile(
          key: ValueKey('series-${item.id}'),
          title: Text(item.title),
          subtitle: Text('${item.watchedEpisodes}/${item.totalEpisodes} episódios assistidos'),
          trailing: IconButton(
            tooltip: 'Marcar episódios lançados da série como assistidos',
            icon: const Icon(Icons.done_all),
            onPressed: item.seasons.isEmpty ? null : () => state.markSeriesWatched(item.id, true),
          ),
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
                  tooltip: 'Alternar episódios lançados da temporada',
                  icon: Icon(season.episodes.isNotEmpty && season.watchedCount == season.episodes.length
                    ? Icons.check_circle : Icons.done_all),
                  onPressed: season.episodes.any(state.isEpisodeReleased) ? () => state.markSeasonWatched(
                    item.id, season.id, season.watchedCount < season.episodes.where(state.isEpisodeReleased).length) : null,
                ),
                children: season.episodes.map((episode) => ListTile(
                  title: Text('E${episode.number}: ${episode.name}'),
                  subtitle: episode.airDate == null ? const Text('Data de lançamento indisponível') : Text(episode.airDate!),
                  trailing: state.isEpisodeReleased(episode)
                    ? Checkbox(value: episode.isWatched, onChanged: (_) => state.toggleEpisodeWatched(item.id, season.id, episode.id))
                    : const Icon(Icons.lock_clock_outlined, size: 20),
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
  String _type='multi', _year='all', _genre='all', _sort='relevance', _rating='all';
  static const _genres=<int,String>{28:'Ação',12:'Aventura',16:'Animação',35:'Comédia',80:'Crime',99:'Documentário',18:'Drama',10751:'Família',14:'Fantasia',27:'Terror',9648:'Mistério',10749:'Romance',878:'Ficção científica',53:'Suspense',10759:'Ação e aventura',10765:'Ficção científica e fantasia'};
  @override
  void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)context.read<AppState>().loadDiscover(type:_type);});}
  @override
  void dispose(){_controller.dispose();super.dispose();}
  Future<void> _search() async {FocusScope.of(context).unfocus();await context.read<AppState>().searchMedia(_controller.text,type:_type);}
  List<MediaItem> _filtered(List<MediaItem> source){
    final result=source.where((item){
      if(_type=='movie'&&item.type!=MediaType.movie)return false;
      if(_type=='tv'&&item.type!=MediaType.series)return false;
      if(_year!='all'&&item.year!=int.tryParse(_year))return false;
      if(_genre!='all'&&!item.genreIds.contains(int.tryParse(_genre)))return false;
      if(_rating!='all'&&(item.rating??0)<(double.tryParse(_rating)??0))return false;
      return true;
    }).toList();
    switch(_sort){
      case 'title':result.sort((a,b)=>a.title.toLowerCase().compareTo(b.title.toLowerCase()));break;
      case 'year':result.sort((a,b)=>(b.year??0).compareTo(a.year??0));break;
      case 'rating':result.sort((a,b)=>(b.rating??0).compareTo(a.rating??0));break;
    }
    return result;
  }
  void _details(MediaItem item)=>showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,builder:(_)=>_MediaDetailsSheet(item:item));
  @override
  Widget build(BuildContext context)=>Consumer<AppState>(builder:(context,state,_){
    final results=_filtered(state.searchResults);
    final genres=_genres.entries.where((e)=>_type=='multi'||(_type=='movie'?e.key<10000:e.key>=10000)).toList();
    if(_genre!='all'&&!genres.any((e)=>e.key.toString()==_genre))_genre='all';
    return CustomScrollView(slivers:[
      SliverPadding(padding:const EdgeInsets.fromLTRB(16,16,16,8),sliver:SliverToBoxAdapter(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[const Expanded(child:_SectionTitle('Explorar')),Text('\${results.length} títulos')]),
        TextField(controller:_controller,textInputAction:TextInputAction.search,onSubmitted:(_)=>_search(),decoration:InputDecoration(
          hintText:'Buscar filmes e séries',prefixIcon:const Icon(Icons.search),
          suffixIcon:IconButton(tooltip:'Pesquisar',onPressed:state.isSearching?null:_search,icon:const Icon(Icons.search)),
          filled:true,border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none))),
        const SizedBox(height:10),
        Wrap(spacing:8,runSpacing:8,children:[
          _filter('Tipo',_type,const {'multi':'Todos','movie':'Filmes','tv':'Séries'},(v){setState(()=>_type=v);if(_controller.text.trim().isNotEmpty){_search();}else{context.read<AppState>().loadDiscover(type:v);}}),
          _filter('Ano',_year,{'all':'Todos',for(var y=DateTime.now().year;y>=1980;y--) '$y':'$y'},(v)=>setState(()=>_year=v),width:105),
          _filter('Gênero',_genre,{'all':'Todos',for(final g in genres) '\${g.key}':g.value},(v)=>setState(()=>_genre=v),width:150),
          _filter('Nota mínima',_rating,const {'all':'Todas','5':'5+','6':'6+','7':'7+','8':'8+','9':'9+'},(v)=>setState(()=>_rating=v),width:130),
          _filter('Ordenar',_sort,const {'relevance':'Relevância','title':'Nome','year':'Lançamento','rating':'Avaliação'},(v)=>setState(()=>_sort=v),width:145),
        ]),
        if(state.isSearching)const Padding(padding:EdgeInsets.only(top:10),child:LinearProgressIndicator()),
        if(state.searchError!=null)Padding(padding:const EdgeInsets.only(top:10),child:Card(child:ListTile(
          leading:const Icon(Icons.cloud_off_outlined),title:Text(state.searchError!),trailing:IconButton(icon:const Icon(Icons.refresh),onPressed:_search)))),
      ]))),
      if(!state.isSearching&&results.isEmpty&&state.searchError==null)
        SliverFillRemaining(hasScrollBody:false,child:Center(child:Padding(padding:const EdgeInsets.all(30),child:Text(
          _controller.text.isEmpty?'Pesquise um filme ou uma série para explorar o catálogo.':'Nenhum título corresponde aos filtros selecionados.',textAlign:TextAlign.center))))
      else SliverPadding(padding:const EdgeInsets.fromLTRB(12,8,12,20),sliver:SliverGrid(
        gridDelegate:const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:148,mainAxisSpacing:12,crossAxisSpacing:10,childAspectRatio:.55),
        delegate:SliverChildBuilderDelegate((context,index)=>_ExplorePosterCard(item:results[index],state:state,onOpen:()=>_details(results[index])),childCount:results.length))),
    ]);
  });
  Widget _filter(String label,String value,Map<String,String> options,ValueChanged<String> changed,{double width=125})=>
    SizedBox(width:width,child:DropdownButtonFormField<String>(value:value,isExpanded:true,decoration:InputDecoration(labelText:label,isDense:true),
      items:options.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value,overflow:TextOverflow.ellipsis))).toList(),
      onChanged:(v){if(v!=null)changed(v);}));
}
class _ExplorePosterCard extends StatelessWidget{
  const _ExplorePosterCard({required this.item,required this.state,required this.onOpen});
  final MediaItem item;final AppState state;final VoidCallback onOpen;
  @override Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Expanded(child:Stack(children:[
      Positioned.fill(child:Material(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(9),clipBehavior:Clip.antiAlias,
        child:InkWell(onTap:onOpen,child:item.posterUrl==null?const Center(child:Icon(Icons.movie_outlined,size:42)):Image.network(item.posterUrl!,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Center(child:Icon(Icons.broken_image_outlined)))))),
      Positioned(right:3,top:3,child:CircleAvatar(radius:17,backgroundColor:Colors.black54,child:IconButton(padding:EdgeInsets.zero,tooltip:'Favoritar',
        icon:const Icon(Icons.favorite_border,color:Colors.white,size:18),onPressed:()=>state.favoriteMedia(item)))),
      Positioned(left:5,bottom:5,child:DecoratedBox(decoration:BoxDecoration(color:Colors.black87,borderRadius:BorderRadius.circular(4)),
        child:Padding(padding:const EdgeInsets.symmetric(horizontal:5,vertical:2),child:Text(item.type==MediaType.series?'Série':'Filme',style:const TextStyle(color:Colors.white,fontSize:10))))),
    ])),
    const SizedBox(height:5),Text(item.title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
    Text('\${item.year??'Ano —'}\${item.rating==null?'':' • \${item.rating!.toStringAsFixed(1)} ★'}',style:Theme.of(context).textTheme.bodySmall),
    Row(children:[
      Expanded(child:TextButton(style:TextButton.styleFrom(padding:EdgeInsets.zero,minimumSize:const Size(0,30)),onPressed:()=>state.addMedia(item),child:const Text('Adicionar',style:TextStyle(fontSize:11)))),
      PopupMenuButton<String>(tooltip:'Adicionar a uma lista',padding:EdgeInsets.zero,icon:const Icon(Icons.playlist_add,size:20),
        onSelected:(id){if(id!='_none')state.addMediaToList(item,id);},
        itemBuilder:(_)=>state.userLists.isEmpty?const [PopupMenuItem(value:'_none',enabled:false,child:Text('Crie uma lista primeiro'))]:
          state.userLists.map((list)=>PopupMenuItem(value:list['id'] as String,child:Text(list['name'] as String))).toList()),
    ]),
  ]);
}
class _MediaDetailsSheet extends StatefulWidget{
  const _MediaDetailsSheet({required this.item});final MediaItem item;
  @override State<_MediaDetailsSheet> createState()=>_MediaDetailsSheetState();
}
class _MediaDetailsSheetState extends State<_MediaDetailsSheet>{
  @override void initState(){super.initState();if(widget.item.type==MediaType.series)WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)context.read<AppState>().loadSeasons(widget.item.id);});}
  @override Widget build(BuildContext context)=>Consumer<AppState>(builder:(context,state,_){
    final matches=state.items.where((e)=>e.id==widget.item.id);final searchMatches=state.searchResults.where((e)=>e.id==widget.item.id);final item=matches.isNotEmpty?matches.first:(searchMatches.isNotEmpty?searchMatches.first:widget.item);final series=item.type==MediaType.series;
    return DefaultTabController(length:series?2:1,child:SizedBox(height:MediaQuery.sizeOf(context).height*.88,child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[
        ClipRRect(borderRadius:BorderRadius.circular(9),child:SizedBox(width:90,height:130,child:item.posterUrl==null?const ColoredBox(color:Colors.black12,child:Icon(Icons.movie)):
          Image.network(item.posterUrl!,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image)))),
        const SizedBox(width:14),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(item.title,style:Theme.of(context).textTheme.titleLarge,maxLines:3,overflow:TextOverflow.ellipsis),
          Text('\${item.year??'Ano indisponível'} • \${series?'Série':'Filme'}'),
          if(item.rating!=null)Text('TMDB \${item.rating!.toStringAsFixed(1)}/10'),
          Wrap(spacing:4,children:[
            IconButton.filledTonal(tooltip:'Favoritar',onPressed:()=>state.favoriteMedia(item),icon:Icon(item.isFavorite?Icons.favorite:Icons.favorite_border)),
            if(series)IconButton.filledTonal(tooltip:'Marcar episódios lançados',onPressed:item.seasons.isEmpty?null:()=>state.markSeriesWatched(item.id,true),icon:const Icon(Icons.done_all)),
            IconButton.filledTonal(tooltip:'Remover da biblioteca',onPressed:()async{await state.removeMedia(item.id);if(context.mounted)Navigator.pop(context);},icon:const Icon(Icons.delete_outline)),
          ]),
        ])),
      ])),
      if(series)const TabBar(tabs:[Tab(text:'Sobre'),Tab(text:'Episódios')]),
      Expanded(child:series?TabBarView(children:[_AboutMedia(item:item,onRate:(rating)=>state.rateMedia(item.id,rating)),_SeriesEpisodes(item:item,state:state)]):_AboutMedia(item:item,onRate:(rating)=>state.rateMedia(item.id,rating))),
      SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(
        onPressed:()async{await state.addMedia(item);if(context.mounted)Navigator.pop(context);},icon:const Icon(Icons.library_add),label:const Text('Adicionar à biblioteca')))),
    ])));
  });
}
class _AboutMedia extends StatelessWidget{
  const _AboutMedia({required this.item,required this.onRate});final MediaItem item;final ValueChanged<int> onRate;
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(18),children:[
    const Text('Sinopse',style:TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:6),Text(item.overview.isEmpty?'Sinopse indisponível.':item.overview),
    const SizedBox(height:16),const Text('Informações',style:TextStyle(fontWeight:FontWeight.bold)),
    Text('Nota TMDB: \${item.rating?.toStringAsFixed(1)??'Indisponível'} / 10'),
    const Text('Nota IMDb: indisponível no provedor atual'),
    const SizedBox(height: 8),const Text('Sua avaliação',style:TextStyle(fontWeight:FontWeight.w600)),
    Row(children:List.generate(5,(index)=>IconButton(
      tooltip:'${index+1} estrela(s)',padding:EdgeInsets.zero,visualDensity:VisualDensity.compact,
      onPressed:()=>onRate(index+1),
      icon:Icon(index<(item.personalRating??0)?Icons.star:Icons.star_border,color:Colors.amber),
    ))),
    Text(item.personalRating==null?'Ainda não avaliado':'Sua nota: ${item.personalRating}/5'),
    Text('Gêneros: \${item.genreIds.isEmpty?'Indisponíveis':item.genreIds.map(_genreLabel).join(', ')}'),
    Text('Ano de lançamento: \${item.year??'Indisponível'}'),
  ]);
}
class _SeriesEpisodes extends StatelessWidget{
  const _SeriesEpisodes({required this.item,required this.state});final MediaItem item;final AppState state;
  @override Widget build(BuildContext context){
    if(state.isLoadingSeasons(item.id))return const Center(child:CircularProgressIndicator());
    if(state.seasonsErrorFor(item.id)!=null)return Center(child:Text(state.seasonsErrorFor(item.id)!));
    if(item.seasons.isEmpty)return const Center(child:Text('Nenhuma temporada disponível.'));
    return ListView(children:item.seasons.map((season){
      final released=season.episodes.where(state.isEpisodeReleased).length;
      return ExpansionTile(title:Text(season.name),subtitle:Text('\${season.watchedCount}/\${season.episodes.length} episódios assistidos'),
        trailing:IconButton(tooltip:'Marcar episódios lançados da temporada',onPressed:released==0?null:()=>state.markSeasonWatched(item.id,season.id,season.watchedCount<released),icon:const Icon(Icons.done_all)),
        children:season.episodes.map((episode){
          final available=state.isEpisodeReleased(episode);
          return ListTile(title:Text('E\${episode.number} • \${episode.name}'),
            subtitle:Text(episode.airDate==null?'Data de lançamento indisponível':'Lançamento: \${episode.airDate}'),
            trailing:available?Checkbox(value:episode.isWatched,onChanged:(_) => state.toggleEpisodeWatched(item.id,season.id,episode.id)):const Icon(Icons.lock_clock_outlined,size:20));
        }).toList());
    }).toList());
  }
}
String _genreLabel(int id){const values={28:'Ação',12:'Aventura',16:'Animação',35:'Comédia',80:'Crime',18:'Drama',14:'Fantasia',27:'Terror',9648:'Mistério',10749:'Romance',878:'Ficção científica',53:'Suspense',10759:'Ação e aventura',10765:'Ficção científica e fantasia'};return values[id]??'Outro';}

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
