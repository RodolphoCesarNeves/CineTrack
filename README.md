# CineTrack

Aplicativo Android em Flutter para acompanhar séries e filmes, organizar listas, registrar episódios assistidos, avaliar conteúdos e acompanhar estatísticas pessoais.

> Estado: fundação inicial. Este documento descreve arquitetura-alvo e fluxos. Uma funcionalidade só deve ser considerada concluída quando implementada e validada por testes e execução Android.

## Objetivos
- Experiência mobile moderna para séries e filmes.
- Português do Brasil por padrão; fallback de metadados para inglês.
- Tema escuro padrão e tema claro opcional.
- Persistência offline dos dados pessoais.
- Catálogo remoto com fallback.
- Backup JSON e merge bidirecional.
- APK Android reproduzível por CI.

## Stack
| Camada | Tecnologia |
|---|---|
| UI | Flutter / Material 3 |
| Linguagem | Dart |
| Estado | Provider |
| Persistência | SQLite / sqflite |
| Preferências | shared_preferences |
| Segredos | flutter_secure_storage |
| HTTP | Dio |
| Imagens | cached_network_image |
| Arquivos | file_picker / share_plus e canal nativo SAF |
| Testes | flutter_test |
| CI | GitHub Actions |

## Arquitetura em camadas
```text
lib/
  main.dart
  app/                 # composição, tema, navegação e localização
  core/                # configuração, erros, rede e utilitários
  domain/
    entities/          # MediaItem, Season, Episode, Rating, UserList
    repositories/      # contratos independentes de implementação
    services/          # regras de progresso, merge e estatísticas
  data/
    local/             # SQLite, DAOs e migrações
    remote/            # clientes TMDB, Trakt, TVMaze e YouTube
    repositories/      # implementação dos contratos
    backup/            # JSON, validação e sincronização
  features/            # discover, watch, movies, lists, profile, settings
  shared/              # componentes reutilizáveis
test/
```

Direção das dependências: UI -> contratos/domínio <- implementações em data. O domínio não depende de Flutter, SQLite ou APIs externas. As telas não fazem chamadas HTTP diretamente.

## Navegação
1. Assistir: séries em andamento, próximo episódio, não iniciadas e agenda.
2. Filmes: favoritos, para assistir, assistidos e lançamentos.
3. Explorar: busca, tendências, lançamentos e recomendações.
4. Listas: coleções pessoais.
5. Perfil: estatísticas, favoritos, configurações e backup.

## Fluxos de uso
### Descobrir e adicionar
1. Busca em todos os tipos, séries ou filmes.
2. TMDB consultado primeiro.
3. Em falha, timeout ou ausência de resultados, tentar Trakt e depois TVMaze (principalmente séries).
4. YouTube complementa trailers e vídeos; não substitui o catálogo.
5. Normalizar respostas para modelos internos, armazenar cache e persistir o item ao adicionar.
6. Imagem ausente usa placeholder local com título e tipo.

### Acompanhar séries
1. Séries adicionadas aparecem em Assistir.
2. Ao expandir uma série, o app carrega temporadas e episódios do TMDB por meio do Worker do CineTrack.
3. É possível marcar/desmarcar cada episódio ou uma temporada inteira; o progresso agregado é recalculado e salvo no JSON local do item.
4. Os episódios e seus estados são serializados junto ao título para preservar os dados na persistência atual.
5. A migração SQLite e o uso de transações de banco continuam pendentes; agenda de exibição também permanece pendente.

### Filmes
Marcar como assistido/favorito/pendente. Somar duração uma única vez quando assistido, evitando duplicidade ao alternar estado.

### Avaliações e listas
A nota pessoal de 1 a 5 estrelas é independente da avaliação do catálogo (TMDB), fica salva no registro da mídia e acompanha o backup JSON. A avaliação só pode ser aplicada a títulos já adicionados à biblioteca. Listas permitem criar, renomear, ordenar e excluir coleções. Remover um item de uma lista não apaga o título da biblioteca.

### Estatísticas
Derivar total de episódios, filmes e duração a partir dos registros assistidos. Durações desconhecidas devem ser identificadas como indisponíveis, não silenciosamente tratadas como zero.

## APIs e fallback
Ordem definida:
1. TMDB: principal catálogo, imagens, temporadas e episódios, acessado pelo Worker `cinetrack`.
2. Trakt: fallback de metadados e calendário.
3. TVMaze: fallback especialmente para séries e episódios.
4. YouTube Data API v3: complemento para trailers e thumbnails.

Regras: timeout curto e configurável; fallback para falha HTTP/rede, timeout ou resposta vazia; erros de autenticação/configuração não devem vazar segredos; normalizar respostas para entidades internas; cache local e suporte offline; respeitar limites, termos e atribuições; idioma pt-BR com fallback en-US.

O Token de Leitura do TMDB fica somente no secret `TMDB_API_KEY` do Worker Cloudflare. O Flutter não envia credenciais TMDB nem inclui chaves no APK. O Client ID público do Trakt pode ser configurado no app para as buscas públicas. A autorização da conta Trakt deverá usar OAuth Authorization Code com PKCE, sem client secret no app; o callback e os escopos ainda precisam ser definidos no cadastro do Trakt.

- TMDB: https://developer.themoviedb.org/
- Trakt: https://trakt.docs.apiary.io/
- TVMaze: https://www.tvmaze.com/api
- YouTube Data API: https://developers.google.com/youtube/v3

## Persistência local
A biblioteca e as listas pessoais são persistidas em SQLite (`cinetrack.db`) nas tabelas `media_items`, `user_lists` e `metadata`. Temporadas e episódios ficam serializados no registro do título para manter a migração retrocompatível. A primeira abertura migra os dados legados de SharedPreferences para SQLite em transação; as chaves antigas só são removidas após o commit. Tema continua em SharedPreferences e segredos permanecem no armazenamento seguro.

Ainda pendentes: tabelas normalizadas `seasons`, `episodes`, `watch_progress`, `ratings`, `user_list_items`, `settings` (sem segredos) e cache de provedores.

## Backup JSON e sincronização

A camada JSON versão 2 valida schema, tamanho, timestamps, IDs e duplicatas; credenciais de API são excluídas. O perfil oferece ações de exportar, importar/vincular e sincronizar. A importação cria uma cópia gerenciada pelo app no diretório persistente de suporte; o vínculo aponta para essa cópia, que sobrevive ao encerramento e reinício do processo. Importar outro JSON válido substitui o vínculo; cancelar ou selecionar um JSON inválido não altera o vínculo anterior. Exportar apenas compartilha uma cópia e não muda o arquivo vinculado.

A sincronização mescla biblioteca e listas pelo `updated_at` (mais recente vence; empate favorece o SQLite local) e grava o resultado mesclado na cópia vinculada. Exclusões são mantidas em tombstones com coleção, ID original, `deleted_at` e `updated_at`, impedindo ressurgimento de registros antigos. O app atualiza timestamps em alterações de mídia e mantém tombstones em SharedPreferences. Ainda é necessária a validação em dispositivo Android real, inclusive encerramento/reabertura, indisponibilidade do armazenamento e gravação do arquivo gerenciado.

Estrutura ilustrativa:
```json
{
  "schema_version": 1,
  "last_updated_at": "2026-12-19T12:00:00.000Z",
  "media_items": [],
  "watch_progress": [],
  "ratings": [],
  "user_lists": [],
  "user_list_items": [],
  "preferences": {}
}
```

Exportação: produzir snapshot consistente, serializar todos os dados pessoais e preferências não secretas e abrir seletor/compartilhamento para salvar localmente ou no Drive.

Importação:
1. Selecionar JSON.
2. Validar tamanho, schema e conteúdo antes de aplicar.
3. Importar em transação, com rollback em erro.
4. Após sucesso, persistir referência/URI do documento e permissão SAF quando suportada.
5. Alterar referência vinculada somente quando o usuário importar explicitamente documento diferente.

Sincronização:
- Verificar acessibilidade do documento vinculado.
- Se estiver indisponível/permissão perdida, limpar só a referência inválida e orientar nova importação.
- Comparar cada registro por chave estável e updated_at.
- Versão mais recente vence; empate tem regra determinística.
- Representar exclusões com tombstones/deleted_at.
- Aplicar merge local em transação e gravar resultado mesclado no documento.
- Exibir contagem de itens atualizados localmente e no arquivo.
- Ser idempotente: sincronizar sem mudanças não gera duplicatas.

No Android, acesso durável requer Storage Access Framework e takePersistableUriPermission via implementação nativa quando o provedor oferecer suporte. Documentos em nuvem podem não permitir escrita durável; nesses casos, informar claramente e solicitar nova seleção/exportação.

## Design system
- Escuro: fundo #0A0A0A, cards #161616.
- Destaque: amarelo #F5C518.
- Concluído: verde #4CAF50.
- Tema claro alternativo.
- Estados de carregamento, erro e vazio; acessibilidade e alvos de toque adequados.
- Ícone: balde de pipoca e rolo de filme, sem texto.

## Segurança
- Sem chaves em código, README, logs ou backups.
- HTTPS para APIs.
- Validar JSON importado e limitar tamanho.
- Permissões Android mínimas.
- Permitir apagar dados e desvincular backup com confirmação.

## Desenvolvimento
Requisitos: Flutter stable, Android SDK/toolchain e JDK compatível com Android Gradle Plugin.
```bash
flutter doctor -v
flutter pub get
dart format .
flutter analyze
flutter test
flutter build apk --release
```

APK esperado: build/app/outputs/flutter-apk/app-release.apk.

## CI
O workflow Android deve configurar Java/Flutter, instalar dependências, validar formatação, executar análise e testes, e gerar APK apenas após validações. O artefato deve ser publicado no GitHub Actions. Não criar release de distribuição sem validar assinatura/versionamento.

## Estratégia de testes
- Unitários: progresso, merge, tombstones, estatísticas e normalização.
- Repositório: fallback, timeout e erros HTTP simulados.
- Banco: CRUD, transações e migrações.
- Backup: round-trip, JSON inválido, conflito, empate, idempotência e URI inacessível.
- Widget: navegação, tema e estados de tela.
- Android real: SAF, importação e escrita no documento local/Drive.

## Roadmap
- [x] Requisitos e arquitetura de referência documentados.
- [x] Fundação Flutter compilável e CI verde.
- [x] Migração inicial de biblioteca e listas de SharedPreferences para SQLite transacional, mantendo episódios serializados por título.
- [ ] Navegação e telas principais.
- [x] Repositório de catálogo TMDB e fallback Trakt/TVMaze com normalização e testes.
- [x] Configuração de chaves TMDB/Trakt em armazenamento seguro Android.
- [x] Busca no Explorar com normalização TMDB/Trakt/TVMaze, estados de carregamento/erro/vazio, grade de pôsteres, filtros de tipo/ano/gênero/classificação etária e ordenação.
- [x] Detalhes do título com abas Sobre/Episódios, favoritos, inclusão em listas, avaliação pessoal e bloqueio de marcação de episódios ainda não lançados.
- [x] Temporadas e episódios individuais com progresso por episódio (TMDB), marcação individual e por temporada com persistência local.
- [ ] Filmes, avaliações, reações e listas.
- [ ] Estatísticas.
- [x] Backup JSON versão 2, exportação/compartilhamento, importação com vínculo persistente gerenciado pelo app, merge bidirecional e tombstones (testes/CI em validação).
- [ ] Integração SAF testada em Android real.
- [ ] Polimento e APK release validado.

## Licenças e atribuições
CineTrack é independente. Marcas, dados, imagens e APIs de terceiros permanecem sujeitos aos termos e políticas de seus respectivos provedores.
