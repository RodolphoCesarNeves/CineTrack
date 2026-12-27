# CineTrack API — Cloudflare Worker

Worker separado do aplicativo Flutter. O diretório de implantação é `worker/`.

## Endpoints

- `GET /health` — verificação de disponibilidade.
- `GET /api/search?q=matrix&type=movie` — pesquisa TMDB.
- `type`: `multi`, `movie` ou `tv`.

## Segredos

Configure no painel do Worker, em **Settings → Variables and Secrets**:

- `TMDB_API_KEY` — Secret (obrigatório).

O segredo nunca deve ser colocado no repositório, no APK ou em logs.

## Implantação

Na integração Git do Cloudflare Workers:

- Root directory: `worker`
- Build command: deixar vazio
- Deploy command: `npx wrangler deploy`

O arquivo `wrangler.jsonc` aponta para `src/index.js`; não há site estático a publicar.

Para implantação local: `cd worker && npx wrangler deploy`.
