import assert from "node:assert/strict";
import test from "node:test";
import { musicChartsPath, musicChartsResponse } from "../src/music-charts.mjs";

const origin = "https://echoes.example";
const worldID = "pl.d25f5d1181894928af76c85c967f8f31";
const env = { APPLE_MUSIC_DEVELOPER_TOKEN: "test-token", MUSIC_CHARTS_MONTHLY_FEED_BASE_URL: "https://licensed.example/charts" };
const song = (prefix, i) => ({ id: `${prefix}-${i}`, title: `${prefix} song ${i}`, artist: `Artist ${i}`, url: `https://music.apple.com/song/${i}` });
const songs = prefix => Array.from({ length: 7 }, (_, i) => song(prefix, i + 1));

function request(country, options = {}) {
  return Object.assign(new Request(`${origin}${musicChartsPath}${options.search ?? ""}`, {
    method: options.method, headers: options.headers,
  }), { cf: { country, timezone: options.timezone ?? "Europe/Warsaw" } });
}

function fixture(url, init) {
  assert.equal(init.redirect, "manual");
  const countryCode = url.pathname.includes("/de/") ? "DE" : "PL";
  if (url.hostname === "licensed.example") {
    assert.equal(init.headers.Authorization, undefined);
    const month = url.pathname.split("/").at(-1).slice(0, -5);
    return Response.json({ countryCode, month, from: `${month}-01`, through: `${month}-08`,
      source: "Licensed source", url: "https://licensed.example/monthly", songs: songs(`${countryCode} monthly`) });
  }
  if (url.hostname === "rss.marketingtools.apple.com") {
    assert.equal(init.headers.Authorization, undefined);
    assert.equal(url.pathname, `/api/v2/${countryCode.toLowerCase()}/music/most-played/5/songs.json`);
    return Response.json({ feed: { country: countryCode.toLowerCase(), results: songs(`${countryCode} daily`).map(row => ({
      id: row.id, kind: "songs", name: row.title, artistName: row.artist, url: row.url,
    })) } });
  }
  assert.equal(init.headers.Authorization, "Bearer test-token");
  assert.equal(url.pathname, `/v1/catalog/us/playlists/${worldID}/tracks`);
  assert.equal(url.searchParams.get("limit"), "5");
  return Response.json({ data: songs("World").map(row => ({
    id: row.id, type: "songs", attributes: { name: row.title, artistName: row.artist, url: row.url },
  })) });
}

test("shares the world chart but selects and caches the two local charts by trusted country", async () => {
  const cached = new Map();
  const cache = { match: key => cached.get(key.url)?.clone(), put: (key, result) => cached.set(key.url, result.clone()) };
  const upstreams = [];
  const options = { cache, now: new Date("2026-12-16T12:00Z"), fetchFeed: (url, init) => {
    upstreams.push(url.href);
    return fixture(url, init);
  } };
  for (const countryCode of ["PL", "DE", "PL"]) {
    const response = await musicChartsResponse(request(countryCode, { headers: { "CF-IPCountry": "US" } }), env, options);
    assert.equal(response.headers.get("Cache-Control"), "no-store");
    const charts = await response.json();
    assert.equal(charts.countryCode, countryCode);
    assert.deepEqual(charts.today.songs, songs(`${countryCode} daily`).slice(0, 5));
    assert.deepEqual(charts.thisMonth.songs, songs(`${countryCode} monthly`).slice(0, 5));
    assert.deepEqual(charts.world.songs, songs("World").slice(0, 5));
  }
  assert.equal(upstreams.length, 5);
});

test("does not assign a home country from a client header or query parameter", async () => {
  const upstreams = [];
  const options = { fetchFeed: (url, init) => { upstreams.push(url.href); return fixture(url, init); } };
  const response = await musicChartsResponse(request("XX", { headers: { "CF-IPCountry": "PL" } }), env, options);
  const charts = await response.json();
  assert.equal(charts.countryCode, null);
  assert.equal(charts.today, null);
  assert.equal(charts.thisMonth, null);
  assert.equal(charts.world.songs[0].id, "World-1");
  assert.equal((await musicChartsResponse(request("DE", { search: "?country=pl" }), env, options)).status, 400);
  assert.equal((await musicChartsResponse(request("DE", { method: "POST" }), env, options)).status, 405);
  assert.equal(upstreams.length, 1);
});

test("uses the current local calendar month and withholds an invalid or unavailable monthly list", async () => {
  const monthURLs = [];
  const options = { now: new Date("2026-12-31T23:15Z"), fetchFeed: (url, init) => {
    if (url.hostname !== "licensed.example") return fixture(url, init);
    monthURLs.push(url.pathname);
    return Response.json({ countryCode: "DE", month: "2027-01", from: "2027-01-01",
      through: "2027-01-01", source: "Provider", url: "https://licensed.example", songs: songs("Other country") });
  } };
  const charts = await (await musicChartsResponse(request("PL"), env, options)).json();
  assert.deepEqual(monthURLs, ["/charts/pl/2027-01.json"]);
  assert.equal(charts.thisMonth, null);
  assert.equal(charts.today.songs.length, 5);
  assert.equal(charts.world.songs.length, 5);
  const unconfigured = await (await musicChartsResponse(request("PL"), {}, options)).json();
  assert.equal(unconfigured.countryCode, "PL");
  assert.equal(unconfigured.today.songs.length, 5);
  assert.equal(unconfigured.thisMonth, null);
  assert.equal(unconfigured.world, null);
});

test("an upstream redirect produces no chart and makes no follow-up request", async () => {
  const requests = [];
  const options = { fetchFeed: (url, init) => {
    assert.equal(init.redirect, "manual");
    requests.push(url.hostname);
    return Response.redirect("https://other.example/", 302);
  } };
  const charts = await (await musicChartsResponse(request("PL"), env, options)).json();
  assert.deepEqual(charts, { countryCode: "PL", today: null, thisMonth: null, world: null });
  assert.deepEqual(requests.sort(), ["api.music.apple.com", "licensed.example", "rss.marketingtools.apple.com"]);
});
