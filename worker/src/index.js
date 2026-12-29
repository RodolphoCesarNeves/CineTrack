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
      signal: AbortSignal.timeout(10000),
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
      return json({ status: "ok", service: "cinetrack" });
    }
    if (url.pathname === "/api/discover") {
      const type = url.searchParams.get("type") || "multi";
      if (!["multi", "movie", "tv"].includes(type)) return json({ error: "invalid_type" }, 400);
      const response = await tmdbRequest("trending/all/week", env, { language: "pt-BR" });
      if (response.ok) {
        const payload = await response.json();
        const results = (payload.results || [])
          .filter(item => item.media_type !== "person")
          .filter(item => type === "multi" || (type === "movie" ? item.media_type === "movie" : item.media_type === "tv"))
          .map(item => ({
            id: String(item.id),
            type: item.media_type,
            title: item.title || item.name || "",
            overview: item.overview || "",
            poster_path: item.poster_path || null,
            backdrop_path: item.backdrop_path || null,
            release_date: item.release_date || item.first_air_date || null,
            vote_average: item.vote_average ?? null,
            genre_ids: item.genre_ids || [],
          }));
        return json({ provider: "tmdb", results });
      }
      if (env.TRAKT_CLIENT_ID) {
        try {
          const kinds = type === "movie" ? ["movies"] : type === "tv" ? ["shows"] : ["movies", "shows"];
          const pages = await Promise.all(kinds.map(async kind => {
            const upstream = await fetch(`https://api.trakt.tv/${kind}/trending`, {
              headers: { "trakt-api-version": "2", "trakt-api-key": env.TRAKT_CLIENT_ID, Accept: "application/json" },
              signal: AbortSignal.timeout(8000),
            });
            return upstream.ok ? await upstream.json() : [];
          }));
          const results = pages.flat();
          if (results.length) return json({ provider: "trakt", results });
        } catch (_) {
          // Keep provider errors sanitized.
        }
      }
      return response;
    }

    if (url.pathname === "/api/search") {
      const query = (url.searchParams.get("q") || "").trim();
      const type = url.searchParams.get("type") || "multi";
      if (query.length < 2 || query.length > 120) {
        return json({ error: "invalid_query", message: "Informe uma busca entre 2 e 120 caracteres." }, 400);
      }
      if (!["multi", "movie", "tv"].includes(type)) return json({ error: "invalid_type" }, 400);

      const endpoint = type === "movie" ? "search/movie" : type === "tv" ? "search/tv" : "search/multi";
      const response = await tmdbRequest(endpoint, env, {
        query,
        language: "pt-BR",
        region: "BR",
        include_adult: "false",
      });
      let payload = null;
      let provider = "tmdb";
      if (response.ok) payload = await response.json();

      // Keep provider credentials on the Worker. A failed or empty TMDB search
      // transparently falls back to Trakt when its public Client ID is configured.
      if ((!payload || !Array.isArray(payload.results) || payload.results.length === 0) && env.TRAKT_CLIENT_ID) {
        try {
          const traktType = type === "movie" ? "movies" : type === "tv" ? "shows" : "movies,shows";
          const traktUrl = new URL(`https://api.trakt.tv/search/${traktType}`);
          traktUrl.searchParams.set("query", query);
          traktUrl.searchParams.set("extended", "full");
          const traktResponse = await fetch(traktUrl, {
            headers: {
              "trakt-api-version": "2",
              "trakt-api-key": env.TRAKT_CLIENT_ID,
              Accept: "application/json",
            },
            signal: AbortSignal.timeout(8000),
          });
          if (traktResponse.ok) {
            const traktRows = await traktResponse.json();
            if (Array.isArray(traktRows) && traktRows.length > 0) {
              return json({ provider: "trakt", page: 1, total_results: traktRows.length, results: traktRows });
            }
          }
        } catch (_) {
          // Continue with the TMDB response/error; never expose upstream secrets.
        }
      }

      if (!payload) return response;
      const results = (payload.results || [])
        .filter(item => item.media_type !== "person")
        .map(item => ({
          id: String(item.id),
          type: item.media_type || (type === "movie" ? "movie" : "tv"),
          title: item.title || item.name || "",
          overview: item.overview || "",
          poster_path: item.poster_path || null,
          backdrop_path: item.backdrop_path || null,
          release_date: item.release_date || item.first_air_date || null,
          vote_average: item.vote_average ?? null,
          genre_ids: item.genre_ids || [],
        }));
      return json({ provider: "tmdb", page: payload.page || 1, total_results: payload.total_results || 0, results });
    }

    const tvRoute = url.pathname.match(/^\/api\/tv\/(\d+)(?:\/season\/(\d+))?$/);
    if (tvRoute) {
      const [, showId, seasonNumber] = tvRoute;
      const path = seasonNumber ? `tv/${showId}/season/${seasonNumber}` : `tv/${showId}`;
      return tmdbRequest(path, env, { language: "pt-BR" });
    }

    return json({ error: "not_found" }, 404);
  },
};
