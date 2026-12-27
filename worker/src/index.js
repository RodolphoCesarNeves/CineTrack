const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Content-Type": "application/json; charset=utf-8",
};

function json(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, ...extraHeaders } });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });
    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);

    if (url.pathname === "/health") {
      return json({ status: "ok", service: "cinetrack" });
    }
    if (url.pathname !== "/api/search") return json({ error: "not_found" }, 404);

    const query = (url.searchParams.get("q") || "").trim();
    const type = url.searchParams.get("type") || "multi";
    if (query.length < 2 || query.length > 120) return json({ error: "invalid_query", message: "Informe uma busca entre 2 e 120 caracteres." }, 400);
    if (!["multi", "movie", "tv"].includes(type)) return json({ error: "invalid_type" }, 400);

    if (!env.TMDB_API_KEY) return json({ error: "provider_not_configured", provider: "tmdb" }, 503);

    const endpoint = type === "movie" ? "search/movie" : type === "tv" ? "search/tv" : "search/multi";
    const apiUrl = new URL("https://api.themoviedb.org/3/" + endpoint);
    apiUrl.searchParams.set("query", query);
    apiUrl.searchParams.set("language", "pt-BR");
    apiUrl.searchParams.set("include_adult", "false");

    try {
      const response = await fetch(apiUrl, {
        headers: { Authorization: "Bearer " + env.TMDB_API_KEY, Accept: "application/json" },
        signal: AbortSignal.timeout(10000),
      });
      if (!response.ok) {
        const unauthorized = response.status === 401 || response.status === 403;
        const status = unauthorized ? 502 : response.status;
        const headers = response.status === 429
          ? { "Retry-After": response.headers.get("Retry-After") || "60" }
          : {};
        return json({
          error: unauthorized ? "provider_auth_failed" : response.status === 429 ? "provider_rate_limited" : "catalog_provider_error",
          provider: "tmdb",
        }, status, headers);
      }
      const payload = await response.json();
      const results = (payload.results || []).filter(item => item.media_type !== "person").map(item => ({
        id: String(item.id),
        type: item.media_type || (type === "movie" ? "movie" : "tv"),
        media_type: item.media_type || (type === "movie" ? "movie" : "tv"),
        title: item.title || item.name || "",
        overview: item.overview || "",
        poster_path: item.poster_path || null,
        backdrop_path: item.backdrop_path || null,
        release_date: item.release_date || item.first_air_date || null,
        vote_average: item.vote_average ?? null,
      }));
      return json({ provider: "tmdb", page: payload.page || 1, total_results: payload.total_results || 0, results });
    } catch (error) {
      return json({ error: "catalog_unavailable", message: "Não foi possível consultar o catálogo no momento." }, 502);
    }
  },
};
