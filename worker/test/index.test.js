import assert from "node:assert/strict";
import { afterEach, test } from "node:test";
import worker from "../src/index.js";

const originalFetch = globalThis.fetch;
const env = { TMDB_API_KEY: "test-token-that-must-not-leak" };

afterEach(() => {
  globalThis.fetch = originalFetch;
});

async function call(path, bindings = env) {
  return worker.fetch(new Request(`https://worker.test${path}`), bindings);
}

test("health does not depend on TMDB credentials", async () => {
  globalThis.fetch = () => assert.fail("health must not call TMDB");
  const response = await call("/health", {});
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { status: "ok", service: "cinetrack", providers: { tmdb: false } });
  const configured = await call("/health", env);
  assert.deepEqual(await configured.json(), { status: "ok", service: "cinetrack", providers: { tmdb: true } });
});

test("search uses the Bearer token and returns safe catalogue fields", async () => {
  let upstreamUrl;
  let authorization;
  globalThis.fetch = async (url, init) => {
    upstreamUrl = new URL(url);
    authorization = init.headers.Authorization;
    return Response.json({
      page: 1,
      total_results: 1,
      results: [{
        id: 603,
        title: "Matrix",
        overview: "Sinopse",
        poster_path: "/matrix.jpg",
        release_date: "1999-03-31",
        vote_average: 8.2,
        vote_count: 1234,
      }],
    });
  };

  const response = await call("/api/search?q=matrix&type=movie");
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.equal(authorization, `Bearer ${env.TMDB_API_KEY}`);
  assert.equal(upstreamUrl.pathname, "/3/search/movie");
  assert.equal(upstreamUrl.searchParams.get("query"), "matrix");
  assert.deepEqual(body.results[0], {
    id: "603",
    type: "movie",
    title: "Matrix",
    original_title: "",
    overview: "Sinopse",
    poster_path: "/matrix.jpg",
    backdrop_path: null,
    release_date: "1999-03-31",
    vote_average: 8.2,
    vote_count: 1234,
    genre_ids: [],
    last_air_date: null,
    status: null,
    certification: null,
  });
  assert.equal(JSON.stringify(body).includes(env.TMDB_API_KEY), false);
});

test("search applies year, genre and Brazilian age certification through TMDB discover", async () => {
  let upstreamUrl;
  globalThis.fetch = async url => {
    upstreamUrl = new URL(url);
    return Response.json({ page: 1, total_results: 2, results: [{
      id: 603,
      title: "Matrix",
      overview: "Sinopse",
      poster_path: "/matrix.jpg",
      release_date: "1999-03-31",
      vote_average: 8.2,
      genre_ids: [878],
    }, {
      id: 604,
      title: "Outro filme",
      overview: "Uma história diferente",
      release_date: "1999-03-31",
      vote_average: 7.1,
      genre_ids: [878],
    }] });
  };

  const response = await call("/api/search?q=matrix&type=movie&year=1999&genre=878&certification=16");
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.equal(upstreamUrl.pathname, "/3/discover/movie");
  assert.equal(upstreamUrl.searchParams.has("with_text_query"), false);
  assert.equal(upstreamUrl.searchParams.get("primary_release_year"), "1999");
  assert.equal(upstreamUrl.searchParams.get("with_genres"), "878");
  assert.equal(upstreamUrl.searchParams.get("certification_country"), "BR");
  assert.equal(upstreamUrl.searchParams.get("certification"), "16");
  assert.equal(body.results.length, 1);
  assert.equal(body.results[0].title, "Matrix");
  assert.deepEqual(body.results[0].genre_ids, [878]);
});

test("multi search with filters queries both movie and TV catalogues", async () => {
  const paths = [];
  globalThis.fetch = async url => {
    paths.push(new URL(url).pathname);
    return Response.json({ results: [] });
  };
  const response = await call("/api/search?q=matrix&type=multi&year=1999");
  assert.equal(response.status, 200);
  assert.deepEqual(paths, [
    ...Array(5).fill("/3/discover/movie"),
    ...Array(5).fill("/3/discover/tv"),
  ]);
});

test("TV detail and season routes are restricted to numeric IDs", async () => {
  const paths = [];
  globalThis.fetch = async url => {
    paths.push(new URL(url).pathname);
    return Response.json({ seasons: [], episodes: [] });
  };
  assert.equal((await call("/api/tv/1399")).status, 200);
  assert.equal((await call("/api/tv/1399/season/1")).status, 200);
  assert.deepEqual(paths, ["/3/tv/1399", "/3/tv/1399/season/1"]);
  assert.equal((await call("/api/tv/not-an-id")).status, 404);
});

test("movie metadata route requests Brazilian release certifications", async () => {
  let upstreamUrl;
  globalThis.fetch = async url => {
    upstreamUrl = new URL(url);
    return Response.json({ id: 603, status: "Released", release_dates: { results: [] } });
  };
  const response = await call("/api/movie/603");
  assert.equal(response.status, 200);
  assert.equal(upstreamUrl.pathname, "/3/movie/603");
  assert.equal(upstreamUrl.searchParams.get("append_to_response"), "release_dates");
});

test("invalid query and type are rejected before calling TMDB", async () => {
  globalThis.fetch = () => assert.fail("invalid input must not call TMDB");
  assert.equal((await call("/api/search?q=x&type=movie")).status, 400);
  assert.equal((await call("/api/search?q=matrix&type=person")).status, 400);
});

test("missing credentials return a configuration error without calling TMDB", async () => {
  globalThis.fetch = () => assert.fail("missing credentials must not call TMDB");
  const response = await call("/api/search?q=matrix&type=movie", {});
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { error: "provider_not_configured", provider: "tmdb" });
});

test("upstream auth errors are sanitized", async () => {
  globalThis.fetch = async () => new Response("private upstream details", { status: 401 });
  const response = await call("/api/search?q=matrix&type=movie");
  const body = await response.text();
  assert.equal(response.status, 502);
  assert.equal(body, JSON.stringify({ error: "upstream_authentication_failed", provider: "tmdb" }));
  assert.equal(body.includes(env.TMDB_API_KEY), false);
  assert.equal(body.includes("private upstream details"), false);
});

test("upstream rate limits remain visible to clients", async () => {
  globalThis.fetch = async () => new Response("", { status: 429 });
  const response = await call("/api/search?q=matrix&type=movie");
  assert.equal(response.status, 429);
  assert.equal(response.headers.get("Retry-After"), "60");
  assert.deepEqual(await response.json(), { error: "rate_limited", provider: "tmdb" });
});

test("network and timeout failures have distinct safe responses", async () => {
  globalThis.fetch = async () => { throw new Error("network details"); };
  let response = await call("/api/search?q=matrix&type=movie");
  assert.equal(response.status, 502);
  assert.deepEqual(await response.json(), { error: "upstream_unavailable", provider: "tmdb" });

  globalThis.fetch = async () => { throw Object.assign(new Error("timeout"), { name: "TimeoutError" }); };
  response = await call("/api/search?q=matrix&type=movie");
  assert.equal(response.status, 504);
  assert.deepEqual(await response.json(), { error: "upstream_timeout", provider: "tmdb" });
});


test("watch provider route returns TMDB streaming availability for a media ID", async () => {
  let upstreamUrl;
  globalThis.fetch = async url => {
    upstreamUrl = new URL(url);
    return Response.json({ id: 603, results: { BR: { flatrate: [{ provider_name: "Globoplay" }] } } });
  };
  const response = await call("/api/movie/603/providers");
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.equal(upstreamUrl.pathname, "/3/movie/603/watch/providers");
  assert.equal(body.results.BR.flatrate[0].provider_name, "Globoplay");
  assert.equal((await call("/api/tv/1399/providers")).status, 200);
});


test("filter-only discovery returns movie and TV results without a search term", async () => {
  const urls = [];
  globalThis.fetch = async url => {
    urls.push(new URL(url));
    return Response.json({ results: [{ id: urls.length, title: "Resultado", name: "Resultado",
      release_date: "2026-01-01", first_air_date: "2026-01-01", vote_average: 8.4, genre_ids: [28] }] });
  };
  const response = await call("/api/search?type=multi&year=2026&genre=28");
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.deepEqual(urls.map(url => url.pathname), ["/3/discover/movie", "/3/discover/tv"]);
  assert.equal(urls[0].searchParams.get("primary_release_year"), "2026");
  assert.equal(urls[1].searchParams.get("first_air_date_year"), "2026");
  assert.equal(urls[0].searchParams.get("with_genres"), "28");
  assert.equal(body.results.length, 2);
});

test("top-rated discovery sorts by vote average and excludes low-vote noise", async () => {
  const upstreamUrls = [];
  globalThis.fetch = async url => {
    upstreamUrls.push(new URL(url));
    return Response.json({ results: [{ id: upstreamUrls.length, title: "Avaliado", vote_average: 9.1 }] });
  };
  const response = await call("/api/search?type=multi&year=2026&sort=rating");
  assert.equal(response.status, 200);
  assert.deepEqual(upstreamUrls.map(url => url.pathname), ["/3/discover/movie", "/3/discover/tv"]);
  for (const upstreamUrl of upstreamUrls) {
    assert.equal(upstreamUrl.searchParams.get("sort_by"), "vote_average.desc");
    assert.equal(upstreamUrl.searchParams.get("vote_count.gte"), "50");
  }
});

test("search without a term or filters is rejected", async () => {
  const response = await call("/api/search?type=multi");
  assert.equal(response.status, 400);
});


test("title-free discovery requires a year before calling TMDB", async () => {
  globalThis.fetch = () => assert.fail("a year is required before calling TMDB");
  const response = await call("/api/search?type=movie&genre=35");
  assert.equal(response.status, 400);
  assert.deepEqual(await response.json(), {
    error: "year_required",
    message: "Selecione um ano para pesquisar sem informar um título.",
  });
});


test("dedicated Brazilian TV ratings and movie release-date routes use TMDB endpoints", async () => {
  const paths = [];
  globalThis.fetch = async url => {
    paths.push(new URL(url).pathname);
    return Response.json({ results: [] });
  };
  assert.equal((await call("/api/tv/250307/content-ratings")).status, 200);
  assert.equal((await call("/api/movie/603/release-dates")).status, 200);
  assert.deepEqual(paths, ["/3/tv/250307/content_ratings", "/3/movie/603/release_dates"]);
});

test("year-only movie discovery calls Discover with the movie release year", async () => {
  let upstreamUrl;
  globalThis.fetch = async url => {
    upstreamUrl = new URL(url);
    return Response.json({ page: 1, total_pages: 1, total_results: 1, results: [{
      id: 603, title: "Resultado de teste", release_date: "2027-01-01", genre_ids: [18],
    }] });
  };
  const response = await call("/api/search?type=movie&year=2027");
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.equal(upstreamUrl.pathname, "/3/discover/movie");
  assert.equal(upstreamUrl.searchParams.get("primary_release_year"), "2027");
  assert.equal(body.results.length, 1);
});


test("filtered title search paginates Discover and finds matches beyond the first page", async () => {
  const requestedPages = [];
  globalThis.fetch = async url => {
    const parsed = new URL(url);
    requestedPages.push(parsed.searchParams.get("page"));
    const page = Number(parsed.searchParams.get("page"));
    return Response.json({
      page,
      total_pages: 6,
      results: page === 1
        ? [{ id: 1, title: "Resultado irrelevante", release_date: "2024-01-01" }]
        : page === 3
          ? [{ id: 250307, name: "The Pitt", first_air_date: "2025-01-09", genre_ids: [18] }]
          : [],
    });
  };
  const response = await call("/api/search?q=the%20pitt&type=tv&year=2025");
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.deepEqual(requestedPages, ["1", "2", "3", "4", "5"]);
  assert.equal(body.results.length, 1);
  assert.equal(body.results[0].id, "250307");
  assert.equal(body.results[0].type, "tv");
});

test("invalid year, genre and Brazilian certification are rejected", async () => {
  globalThis.fetch = () => assert.fail("invalid filters must not call TMDB");
  assert.equal((await call("/api/search?type=movie&year=20x5")).status, 400);
  assert.equal((await call("/api/search?type=movie&year=2025&genre=drama")).status, 400);
  assert.equal((await call("/api/search?type=movie&year=2025&certification=TV-MA")).status, 400);
});

test("The Pitt Brazilian metadata endpoints return dedicated TMDB resources", async () => {
  const paths = [];
  globalThis.fetch = async url => {
    const pathname = new URL(url).pathname;
    paths.push(pathname);
    if (pathname.endsWith("/content_ratings")) {
      return Response.json({ results: [{ iso_3166_1: "BR", rating: "14" }] });
    }
    if (pathname.endsWith("/watch/providers")) {
      return Response.json({ results: { BR: { flatrate: [
        { provider_name: "Prime Video", logo_path: "/prime.png" },
      ] } } });
    }
    return Response.json({ id: 250307, name: "The Pitt" });
  };
  const details = await (await call("/api/tv/250307")).json();
  const ratings = await (await call("/api/tv/250307/content-ratings")).json();
  const providers = await (await call("/api/tv/250307/providers")).json();
  assert.equal(details.id, 250307);
  assert.equal(ratings.results.find(row => row.iso_3166_1 === "BR").rating, "14");
  assert.equal(providers.results.BR.flatrate[0].provider_name, "Prime Video");
  assert.deepEqual(paths, ["/3/tv/250307", "/3/tv/250307/content_ratings", "/3/tv/250307/watch/providers"]);
});
