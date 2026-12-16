export const musicChartsPath = "/v1/music-charts";
const worldPlaylistID = "pl.d25f5d1181894928af76c85c967f8f31";
const dailyCacheSeconds = 60 * 60;
const missingCacheSeconds = 5 * 60;
const maxFeedBytes = 512 * 1024;

export async function musicChartsResponse(request, env, {
  fetchFeed = fetch, cache = globalThis.caches?.default, now = new Date(),
} = {}) {
  const headers = { "Cache-Control": "no-store" };
  const url = new URL(request.url);
  if (url.protocol !== "https:" || url.search || url.hash) {
    return Response.json({ error: "INVALID_REQUEST" }, { status: 400, headers });
  }
  if (request.method !== "GET") {
    return Response.json({ error: "METHOD_NOT_ALLOWED" }, { status: 405, headers: { ...headers, Allow: "GET" } });
  }

  const country = request.cf?.country;
  const countryCode = typeof country === "string" && /^[A-Z]{2}$/.test(country) && country !== "XX" ? country : null;
  const day = calendarDay(now, request.cf?.timezone);
  const month = day.slice(0, 7);
  const token = env.APPLE_MUSIC_DEVELOPER_TOKEN;
  const monthlyFeed = env.MUSIC_CHARTS_MONTHLY_FEED_BASE_URL;
  const [today, thisMonth, world] = await Promise.all([
    countryCode ? cached(cache, url, `daily/${countryCode}`,
      () => appleCountryChart(fetchFeed, countryCode)) : null,
    countryCode && monthlyFeed ? cached(cache, url, `monthly/${countryCode}/${month}/${day}`,
      () => monthlyChart(fetchFeed, monthlyFeed, countryCode, month, day)) : null,
    token ? cached(cache, url, "world", () => appleWorldChart(fetchFeed, token)) : null,
  ]);
  return Response.json({ countryCode, today, thisMonth, world }, { headers });
}

function calendarDay(date, timeZone) {
  try {
    const parts = new Intl.DateTimeFormat("en-CA", {
      timeZone: timeZone || "UTC", year: "numeric", month: "2-digit", day: "2-digit",
    }).formatToParts(date);
    const part = type => parts.find(item => item.type === type).value;
    return `${part("year")}-${part("month")}-${part("day")}`;
  } catch {
    return date.toISOString().slice(0, 10);
  }
}

async function cached(cache, origin, key, read) {
  // Edge cache keys are selected on the server. They are never public route parameters.
  const cacheKey = new Request(new URL(`/__echoes_cache/music-charts/v2/${key}`, origin));
  try {
    const hit = await cache?.match(cacheKey);
    if (hit) return await hit.json();
  } catch { /* An edge cache outage must not prevent reading the source. */ }

  const result = await read().catch(() => null);
  try {
    await cache?.put(cacheKey, Response.json(result, {
      headers: { "Cache-Control": `public, max-age=${result ? dailyCacheSeconds : missingCacheSeconds}` },
    }));
  } catch { /* The next request can try again. */ }
  return result;
}

async function appleCountryChart(fetchFeed, countryCode) {
  const store = countryCode.toLowerCase();
  const url = new URL(`https://rss.marketingtools.apple.com/api/v2/${store}/music/most-played/5/songs.json`);
  const { feed } = await readFeed(fetchFeed, url);
  if (feed?.country !== store) return null;
  const songs = topSongs(feed.results?.map(item => item?.kind === "songs" ? {
    id: item.id, title: item.name, artist: item.artistName, url: item.url,
  } : null), "music.apple.com");
  return songs ? { source: "Apple Music", url: `https://music.apple.com/${store}/charts`, songs } : null;
}

async function appleWorldChart(fetchFeed, token) {
  // The storefront resolves a known Global playlist ID. It does not select the US chart.
  const url = new URL(`https://api.music.apple.com/v1/catalog/us/playlists/${worldPlaylistID}/tracks?limit=5`);

  const payload = await readFeed(fetchFeed, url, { Authorization: `Bearer ${token}` });
  const songs = topSongs(payload.data?.map(item => item?.type === "songs" ? {
    id: item.id, title: item.attributes?.name, artist: item.attributes?.artistName, url: item.attributes?.url,
  } : null), "music.apple.com");
  return songs ? { source: "Apple Music", url: `https://music.apple.com/playlist/top-100-global/${worldPlaylistID}`, songs } : null;
}

async function monthlyChart(fetchFeed, baseURL, countryCode, month, day) {
  const base = new URL(baseURL);
  if (!httpsLink(baseURL) || base.search) return null;
  if (!base.pathname.endsWith("/")) base.pathname += "/";
  const payload = await readFeed(fetchFeed, new URL(`${countryCode.toLowerCase()}/${month}.json`, base));
  if (payload.countryCode !== countryCode || payload.month !== month ||
    !isDateInMonth(payload.from, month) || !isDateInMonth(payload.through, month) ||
    payload.from > payload.through || payload.through > day) return null;

  const source = shortText(payload.source);
  const url = httpsLink(payload.url);
  const songs = topSongs(payload.songs);
  return source && url && songs ? { source, url, from: payload.from, through: payload.through, songs } : null;
}

function isDateInMonth(value, month) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value) || !value.startsWith(`${month}-`)) return false;
  const parsed = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
}

function topSongs(items, host) {
  if (!Array.isArray(items) || !items.length) return null;
  const songs = [];
  const ids = new Set();
  for (const item of items.slice(0, 5)) {
    const id = shortText(item?.id);
    const title = shortText(item?.title);
    const artist = shortText(item?.artist);
    const url = httpsLink(item?.url, host);
    if (!id || ids.has(id) || !title || !artist || !url) return null;
    ids.add(id);
    songs.push({ id, title, artist, url });
  }
  return songs;
}

function shortText(value) {
  return typeof value === "string" && value.trim() && value.length <= 384 ? value.trim() : null;
}

function httpsLink(value, host) {
  if (typeof value !== "string" || value.length > 2048) return null;
  try {
    const url = new URL(value);
    return url.protocol === "https:" && !url.username && !url.password && !url.port && !url.hash &&
      (!host || url.hostname === host) ? url.href : null;
  } catch { return null; }
}

async function readFeed(fetchFeed, url, headers = {}) {
  const response = await fetchFeed(url, {
    headers: { Accept: "application/json", ...headers },
    redirect: "manual", signal: AbortSignal.timeout(6000),
  });
  if (!response.ok || !response.body || Number(response.headers.get("Content-Length")) > maxFeedBytes) {
    await response.body?.cancel();
    throw new Error("Music chart source unavailable");
  }
  const reader = response.body.getReader();
  const decoder = new TextDecoder("utf-8", { fatal: true });
  let bytes = 0;
  let text = "";
  try {
    for (let result = await reader.read(); !result.done; result = await reader.read()) {
      bytes += result.value.byteLength;
      if (bytes > maxFeedBytes) throw new Error("Music chart source too large");
      text += decoder.decode(result.value, { stream: true });
    }
    return JSON.parse(text + decoder.decode());
  } finally {
    await reader.cancel().catch(() => {});
    reader.releaseLock();
  }
}
