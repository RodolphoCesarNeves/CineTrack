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
  assert.deepEqual(await response.json(), { status: "ok", service: "cinetrack" });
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
    overview: "Sinopse",
    poster_path: "/matrix.jpg",
    backdrop_path: null,
    release_date: "1999-03-31",
    vote_average: 8.2,
  });
  assert.equal(JSON.stringify(body).includes(env.TMDB_API_KEY), false);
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


test("falls back to Trakt server-side when TMDB returns an empty catalogue", async () => {
  const calls = [];
  globalThis.fetch = async (url, init) => {
    const parsed = new URL(url);
    calls.push({ url: parsed, headers: init.headers });
    if (parsed.hostname === "api.themoviedb.org") return Response.json({ page: 1, total_results: 0, results: [] });
    return Response.json([{
      type: "show",
      show: { title: "Breaking Bad", year: 2008, ids: { tmdb: 1396, trakt: 1 }, overview: "Drama" },
    }]);
  };
  const response = await call("/api/search?q=breaking%20bad&type=tv", {
    ...env,
    TRAKT_CLIENT_ID: "public-trakt-client-id",
  });
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.equal(body.provider, "trakt");
  assert.equal(body.results[0].show.title, "Breaking Bad");
  assert.equal(calls[1].url.hostname, "api.trakt.tv");
  assert.equal(calls[1].headers["trakt-api-key"], "public-trakt-client-id");
  assert.equal(JSON.stringify(body).includes("public-trakt-client-id"), false);
});

test("does not call Trakt when its server-side Client ID is not configured", async () => {
  let calls = 0;
  globalThis.fetch = async () => {
    calls++;
    return Response.json({ page: 1, total_results: 0, results: [] });
  };
  const response = await call("/api/search?q=unknown%20title&type=movie", env);
  assert.equal(response.status, 200);
  assert.equal((await response.json()).results.length, 0);
  assert.equal(calls, 1);
});


test("discover returns trending movies and series with genres and poster metadata", async () => {
  globalThis.fetch = async url => {
    assert.equal(new URL(url).pathname, "/3/trending/all/week");
    return Response.json({ results: [
      { id: 1, media_type: "movie", title: "Filme", poster_path: "/film.jpg", genre_ids: [28], vote_average: 8 },
      { id: 2, media_type: "tv", name: "Série", poster_path: "/show.jpg", genre_ids: [18], vote_average: 9 },
      { id: 3, media_type: "person", name: "Pessoa" },
    ] });
  };
  const response = await call("/api/discover?type=multi");
  const body = await response.json();
  assert.equal(response.status, 200);
  assert.equal(body.provider, "tmdb");
  assert.equal(body.results.length, 2);
  assert.deepEqual(body.results[0].genre_ids, [28]);
  assert.equal(body.results[1].type, "tv");
});

test("discover validates requested media type before contacting providers", async () => {
  globalThis.fetch = () => assert.fail("invalid type must not call TMDB");
  assert.equal((await call("/api/discover?type=person")).status, 400);
});
