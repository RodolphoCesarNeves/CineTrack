const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Content-Type": "application/json; charset=utf-8",
};

function json(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, ...extraHeaders },
  });
}

function providerError(status, details = {}) {
  if (status === 401 || status === 403) {
    return json({ error: "upstream_authentication_failed", provider: "tmdb" }, 502);
  }
  if (status === 429) {
    return json({ error: "rate_limited", provider: "tmdb" }, 429, { "Retry-After": "60" });
  }
  return json({ error: "upstream_error", provider: "tmdb", provider_status: status, ...details }, 502);
}

async function tmdbRequest(path, env, query = {}) {
  if (!env.TMDB_API_KEY) {
    return json({ error: "provider_not_configured", provider: "tmdb" }, 503);
  }

  const apiUrl = new URL(`https://api.themoviedb.org/3/${path}`);
  for (const [key, value] of Object.entries(query)) {
    if (value !== undefined && value !== null) apiUrl.searchParams.set(key, String(value));
  }

  try {
    const response = await fetch(apiUrl, {
      headers: { Authorization: `Bearer ${env.TMDB_API_KEY}`, Accept: "application/json" },
      signal: AbortSignal.timeout(12000),
    });
    if (!response.ok) return providerError(response.status);
    return json(await response.json());
  } catch (error) {
    if (error?.name === "TimeoutError" || error?.name === "AbortError") {
      return json({ error: "upstream_timeout", provider: "tmdb" }, 504);
    }
    return json({ error: "upstream_unavailable", provider: "tmdb" }, 502);
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });
    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);

    if (url.pathname === "/health") {
      return json({ status: "ok", service: "cinetrack", providers: { tmdb: Boolean(env.TMDB_API_KEY) } });
    }
    if (url.pathname === "/api/search") {
      const query = (url.searchParams.get("q") || "").trim();
      const type = url.searchParams.get("type") || "multi";
      if (query.length > 120 || query.length === 1) {
        return json({ error: "invalid_query", message: "A busca deve ter entre 2 e 120 caracteres." }, 400);
      }
      if (!["multi", "movie", "tv"].includes(type)) return json({ error: "invalid_type" }, 400);

      const year = url.searchParams.get("year");
      const genre = url.searchParams.get("genre");
      const certification = url.searchParams.get("certification");
      const sort = url.searchParams.get("sort") || "popular";
      if (year && !/^\\d{4}$/.test(year)) return json({ error: "invalid_year" }, 400);
      if (genre && !/^\\d+$/.test(genre)) return json({ error: "invalid_genre" }, 400);
      if (certification && !["L", "10", "12", "14", "16", "18"].includes(certification)) {
        return json({ error: "invalid_certification" }, 400);
      }
      if (!["popular", "rating"].includes(sort)) return json({ error: "invalid_sort" }, 400);
      if (!query && !year) return json({
        error: "year_required",
        message: "Selecione um ano para pesquisar sem informar um título.",
      }, 400);

      const hasDiscoverFilters = Boolean(year || genre || certification || sort === "rating");
      const endpoints = hasDiscoverFilters && type === "multi"
        ? ["movie", "tv"]
        : [type === "movie" ? "movie" : type === "tv" ? "tv" : "multi"];
      const pages = query && hasDiscoverFilters ? 5 : 1;
      const requests = endpoints.flatMap(mediaKind => Array.from({ length: pages }, (_, index) => {
        const endpoint = hasDiscoverFilters
          ? `discover/${mediaKind}`
          : mediaKind === "movie" ? "search/movie" : mediaKind === "tv" ? "search/tv" : "search/multi";
        const params = {
          query: hasDiscoverFilters ? undefined : query,
          page: index + 1,
          language: "pt-BR",
          region: "BR",
          include_adult: "false",
          ...(mediaKind === "movie" && year ? { primary_release_year: year } : {}),
          ...(mediaKind === "tv" && year ? { first_air_date_year: year } : {}),
          ...(genre ? { with_genres: genre } : {}),
          ...(certification ? { certification_country: "BR", certification } : {}),
          sort_by: sort === "rating" ? "vote_average.desc" : "popularity.desc",
          ...(sort === "rating" ? { "vote_count.gte": 50 } : {}),
        };
        return (async () => {
          const response = await tmdbRequest(endpoint, env, params);
          if (!response.ok) return { response };
          return { mediaKind, payload: await response.json() };
        })();
      }));
      const settled = await Promise.all(requests);
      const failed = settled.find(result => result.response);
      if (failed) return failed.response;

      const normalizedTerm = query.toLocaleLowerCase("pt-BR");
      const results = settled.flatMap(({ mediaKind, payload }) => (payload.results || [])
        .filter(item => item.media_type !== "person")
        .map(item => ({
          id: String(item.id),
          type: item.media_type || (mediaKind === "movie" ? "movie" : mediaKind === "tv" ? "tv" : "movie"),
          title: item.title || item.name || "",
          original_title: item.original_title || item.original_name || "",
          overview: item.overview || "",
          poster_path: item.poster_path || null,
          backdrop_path: item.backdrop_path || null,
          release_date: item.release_date || item.first_air_date || null,
          last_air_date: item.last_air_date || null,
          status: item.status || null,
          certification: item.certification || null,
          vote_average: item.vote_average ?? null,
          vote_count: item.vote_count ?? null,
          genre_ids: item.genre_ids || [],
        })))
        .filter(item => !query || [item.title, item.original_title]
          .some(value => value.toLocaleLowerCase("pt-BR").includes(normalizedTerm)));
      const unique = [...new Map(results.map(item => [`${item.type}:${item.id}`, item])).values()];
      return json({ provider: "tmdb", page: 1, total_results: unique.length, results: unique });
    }

    const tvRoute = url.pathname.match(/^\/api\/tv\/(\d+)(?:\/season\/(\d+))?$/);
    if (tvRoute) {
      const [, showId, seasonNumber] = tvRoute;
      const path = seasonNumber ? `tv/${showId}/season/${seasonNumber}` : `tv/${showId}`;
      return tmdbRequest(path, env, { language: "pt-BR", append_to_response: seasonNumber ? undefined : "content_ratings" });
    }

    const tvRatingsRoute = url.pathname.match(/^\/api\/tv\/(\d+)\/content-ratings$/);
    if (tvRatingsRoute) {
      return tmdbRequest(`tv/${tvRatingsRoute[1]}/content_ratings`, env);
    }

    const movieReleasesRoute = url.pathname.match(/^\/api\/movie\/(\d+)\/release-dates$/);
    if (movieReleasesRoute) {
      return tmdbRequest(`movie/${movieReleasesRoute[1]}/release_dates`, env);
    }

    const providerRoute = url.pathname.match(/^\/api\/(movie|tv)\/(\d+)\/providers$/);
    if (providerRoute) {
      const [, kind, mediaId] = providerRoute;
      return tmdbRequest(`${kind}/${mediaId}/watch/providers`, env);
    }

    const movieRoute = url.pathname.match(/^\/api\/movie\/(\d+)$/);
    if (movieRoute) {
      return tmdbRequest(`movie/${movieRoute[1]}`, env, {
        language: "pt-BR",
        append_to_response: "release_dates",
      });
    }

    return json({ error: "not_found" }, 404);
  },
};
