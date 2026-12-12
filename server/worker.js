// Společná tabulka časů Apex Blitz: Cloudflare Worker + D1. Statický web obsluhují assets.
const TRACKS = new Set(["canyon_run"]);
const KEEP = 100;
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};
const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...CORS },
  });

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname !== "/api/times") return env.ASSETS ? env.ASSETS.fetch(req) : new Response("Not found", { status: 404 });
    if (req.method === "OPTIONS") return new Response(null, { headers: CORS });

    if (req.method === "GET") {
      const track = url.searchParams.get("track") || "";
      if (!TRACKS.has(track)) return json({ error: "track" }, 400);
      const limit = Math.min(parseInt(url.searchParams.get("limit") || "10", 10) || 10, 50);
      const { results } = await env.DB.prepare(
        "SELECT name, time, color, date, ts FROM times WHERE track = ? ORDER BY time ASC LIMIT ?"
      ).bind(track, limit).all();
      const total = await env.DB.prepare("SELECT COUNT(*) AS n FROM times WHERE track = ?").bind(track).first("n");
      return json({ rows: results, total });
    }

    if (req.method === "POST") {
      let b;
      try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
      const track = String(b.track || "");
      const time = Number(b.time);
      const name = String(b.name || "Pilot").replace(/[\u0000-\u001f<>]/g, "").trim().slice(0, 14) || "Pilot";
      const color = /^[0-9a-fA-F]{6}$/.test(String(b.color || "")) ? String(b.color).toLowerCase() : "e10600";
      const date = String(b.date || "").slice(0, 16);
      if (!TRACKS.has(track) || !Number.isFinite(time) || time < 1 || time > 3600) return json({ error: "invalid" }, 400);
      const ts = Math.floor(Date.now() / 1000);
      await env.DB.prepare("INSERT INTO times (track, name, time, color, date, ts) VALUES (?,?,?,?,?,?)")
        .bind(track, name, time, color, date, ts).run();
      await env.DB.prepare(
        "DELETE FROM times WHERE track = ? AND id NOT IN (SELECT id FROM times WHERE track = ? ORDER BY time ASC LIMIT ?)"
      ).bind(track, track, KEEP).run();
      const rank = await env.DB.prepare("SELECT COUNT(*) AS n FROM times WHERE track = ? AND time < ?").bind(track, time).first("n");
      return json({ rank });
    }
    return json({ error: "method" }, 405);
  },
};
