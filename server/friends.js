import { sendPush } from "./push.js";
import { autoStartIfFull } from "./tournament.js";
// Přátelé (vzájemná, se schválením) a pozvánky do turnaje. Navenek se používá jen veřejné ID (`public_id`),
// nikdy interní id účtu ani e-mail.
const MAX_FRIENDS = 100;
const MAX_INVITES_HOUR = 30;

const cleanPid = (s) => String(s || "").toUpperCase().replace(/[^0-9A-F-]/g, "").slice(0, 9);
const colorOf = (profile) => { try { return JSON.parse(profile || "{}").p || "e10600"; } catch { return "e10600"; } };
const brief = (r) => ({ pid: r.public_id, name: r.name, color: colorOf(r.profile), xp: r.xp || 0 });
// Stav přítele: `seen` = unix čas poslední aktivity (0 = skrytý nebo neznámý), `act` = "menu" / "race".
const ONLINE_S = 40;
const briefFriend = (r, now) => {
  const vis = r.show_online !== 0 && r.last_seen > 0;
  return { ...brief(r), seen: vis ? r.last_seen : 0, act: vis && now - r.last_seen <= ONLINE_S ? r.activity || "menu" : "" };
};

async function byPid(env, pid) {
  if (!/^[0-9A-F]{4}-[0-9A-F]{4}$/.test(pid)) return null;
  return await env.DB.prepare("SELECT id, public_id, name, profile, xp, stats FROM users WHERE public_id = ?").bind(pid).first();
}
async function relation(env, a, b) {
  return await env.DB.prepare(
    "SELECT user_id, friend_id, status FROM friendships WHERE (user_id = ?1 AND friend_id = ?2) OR (user_id = ?2 AND friend_id = ?1)"
  ).bind(a, b).first();
}

export async function handleFriends(req, env, url, h) {
  const { json } = h;
  const path = url.pathname;
  const user = await h.user(req, env);
  if (!user) return json({ error: "auth" }, 401);
  const now = Math.floor(Date.now() / 1000);

  if (path === "/api/friends" && req.method === "GET") {
    // Každé načtení seznamu je i „tep“ hráče: zapíše se aktivita a viditelnost (zápis nejvýš jednou za 25 s).
    const act = url.searchParams.get("st") === "race" ? "race" : "menu";
    const vis = url.searchParams.get("vis") === "0" ? 0 : 1;
    await env.DB.prepare(
      "UPDATE users SET last_seen = ?1, activity = ?2, show_online = ?3 WHERE id = ?4 AND (last_seen < ?1 - 25 OR activity != ?2 OR show_online != ?3)"
    ).bind(now, act, vis, user.id).run();
    const { results: rows } = await env.DB.prepare(
      "SELECT f.user_id AS a, f.friend_id AS b, f.status AS status, u.public_id, u.name, u.profile, u.xp, u.last_seen, u.activity, u.show_online " +
      "FROM friendships f JOIN users u ON u.id = CASE WHEN f.user_id = ?1 THEN f.friend_id ELSE f.user_id END " +
      "WHERE f.user_id = ?1 OR f.friend_id = ?1 ORDER BY u.name COLLATE NOCASE"
    ).bind(user.id).all();
    const friends = [], incoming = [], outgoing = [];
    for (const r of rows) {
      if (r.status === "accepted") friends.push(briefFriend(r, now));
      else if (r.a === user.id) outgoing.push(brief(r));
      else incoming.push(brief(r));
    }
    const { results: inv } = await env.DB.prepare(
      "SELECT i.tid AS tid, t.name AS tname, u.name AS from_name, u.public_id AS from_pid " +
      "FROM tournament_invites i JOIN tournaments t ON t.id = i.tid JOIN users u ON u.id = i.from_id " +
      "WHERE i.to_id = ? AND t.end_ts > ? ORDER BY i.ts DESC LIMIT 30"
    ).bind(user.id, now).all();
    return json({ me: { pid: user.public_id, name: user.name }, friends, incoming, outgoing, invites: inv });
  }

  if (req.method !== "POST" && !(path === "/api/friends/profile" && req.method === "GET")) return json({ error: "method" }, 405);

  if (path === "/api/friends/profile") {
    const t = await byPid(env, cleanPid(url.searchParams.get("pid")));
    if (!t) return json({ error: "not_found" }, 404);
    if (t.id !== user.id) {
      const rel = await relation(env, user.id, t.id);
      if (!rel || rel.status !== "accepted") return json({ error: "not_friends" }, 403);
    }
    const pk = "u:" + t.id;
    const medals = (await env.DB.prepare("SELECT place, COUNT(*) AS n FROM track_medals WHERE pkey = ? GROUP BY place").bind(pk).all()).results;
    const seasons = (await env.DB.prepare("SELECT place, season FROM season_results WHERE pkey = ? ORDER BY season DESC LIMIT 12").bind(pk).all()).results;
    let stats = {}; try { stats = JSON.parse(t.stats || "{}"); } catch {}
    return json({ ...brief(t), profile: t.profile, stats, medals, seasons });
  }

  let b; try { b = await req.json(); } catch { return json({ error: "json" }, 400); }

  if (path === "/api/friends/request") {
    const t = await byPid(env, cleanPid(b.pid));
    if (!t) return json({ error: "not_found" }, 404);
    if (t.id === user.id) return json({ error: "self" }, 400);
    const rel = await relation(env, user.id, t.id);
    if (rel) {
      if (rel.status === "accepted") return json({ ok: true, state: "friends" });
      if (rel.user_id === user.id) return json({ ok: true, state: "pending" });
      // Druhá strana už žádost poslala: vzájemná žádost = rovnou přátelé.
      await env.DB.prepare("UPDATE friendships SET status = 'accepted', ts = ? WHERE user_id = ? AND friend_id = ?").bind(now, t.id, user.id).run();
      return json({ ok: true, state: "friends" });
    }
    const n = await env.DB.prepare("SELECT COUNT(*) AS n FROM friendships WHERE user_id = ?1 OR friend_id = ?1").bind(user.id).first("n");
    if (n >= MAX_FRIENDS) return json({ error: "limit" }, 409);
    const recent = await env.DB.prepare("SELECT COUNT(*) AS n FROM friendships WHERE user_id = ? AND ts > ?").bind(user.id, now - 3600).first("n");
    if (recent >= 20) return json({ error: "rate" }, 429);
    await env.DB.prepare("INSERT INTO friendships (user_id, friend_id, status, ts) VALUES (?,?, 'pending', ?)").bind(user.id, t.id, now).run();
    h.wait(sendPush(env, t.id, "Apex Blitz", `${user.name} ti poslal žádost o přátelství.`, "friend:" + user.id, 3600));
    return json({ ok: true, state: "pending", name: t.name });
  }

  if (path === "/api/friends/respond") {
    const t = await byPid(env, cleanPid(b.pid));
    if (!t) return json({ error: "not_found" }, 404);
    const rel = await relation(env, user.id, t.id);
    if (!rel || rel.status !== "pending" || rel.friend_id !== user.id) return json({ error: "no_request" }, 404);
    if (b.accept) await env.DB.prepare("UPDATE friendships SET status = 'accepted', ts = ? WHERE user_id = ? AND friend_id = ?").bind(now, t.id, user.id).run();
    else await env.DB.prepare("DELETE FROM friendships WHERE user_id = ? AND friend_id = ?").bind(t.id, user.id).run();
    return json({ ok: true });
  }

  if (path === "/api/friends/remove") {
    const t = await byPid(env, cleanPid(b.pid));
    if (!t) return json({ error: "not_found" }, 404);
    await env.DB.prepare("DELETE FROM friendships WHERE (user_id = ?1 AND friend_id = ?2) OR (user_id = ?2 AND friend_id = ?1)").bind(user.id, t.id).run();
    await env.DB.prepare("DELETE FROM tournament_invites WHERE (to_id = ?1 AND from_id = ?2) OR (to_id = ?2 AND from_id = ?1)").bind(user.id, t.id).run();
    return json({ ok: true });
  }

  // Pozvání přátel do turnaje: smí člen turnaje, jen přátele, jen do turnaje, který ještě nezačal.
  if (path === "/api/friends/invite") {
    const tid = String(b.id || "").toUpperCase();
    const t = await env.DB.prepare("SELECT id, kind, status, max_players, end_ts FROM tournaments WHERE id = ?").bind(tid).first();
    if (!t) return json({ error: "not_found" }, 404);
    if (t.end_ts <= now || (t.kind === "duel" && t.status !== "open")) return json({ error: "closed" }, 409);
    const member = await env.DB.prepare("SELECT 1 AS x FROM tournament_players WHERE tid = ? AND user_id = ?").bind(tid, user.id).first();
    if (!member) return json({ error: "not_member" }, 403);
    const pids = Array.isArray(b.pids) ? b.pids.slice(0, 16) : [];
    const recent = await env.DB.prepare("SELECT COUNT(*) AS n FROM tournament_invites WHERE from_id = ? AND ts > ?").bind(user.id, now - 3600).first("n");
    if (recent + pids.length > MAX_INVITES_HOUR) return json({ error: "rate" }, 429);
    let sent = 0;
    for (const p of pids) {
      const f = await byPid(env, cleanPid(p));
      if (!f) continue;
      const rel = await relation(env, user.id, f.id);
      if (!rel || rel.status !== "accepted") continue;
      if (await env.DB.prepare("SELECT 1 AS x FROM tournament_players WHERE tid = ? AND user_id = ?").bind(tid, f.id).first()) continue;
      await env.DB.prepare("INSERT OR IGNORE INTO tournament_invites (tid, to_id, from_id, ts) VALUES (?,?,?,?)").bind(tid, f.id, user.id, now).run();
      sent++;
      h.wait(sendPush(env, f.id, "Apex Blitz", `${user.name} tě zve do turnaje ${tid}.`, "invite:" + tid, 3600));
    }
    return json({ ok: true, sent });
  }

  // Odpověď na pozvánku. Přijetí = připojení do turnaje (stejné podmínky jako /api/tournament/join).
  if (path === "/api/friends/invite/respond") {
    const tid = String(b.id || "").toUpperCase();
    const inv = await env.DB.prepare("SELECT 1 AS x FROM tournament_invites WHERE tid = ? AND to_id = ?").bind(tid, user.id).first();
    if (!inv) return json({ error: "no_invite" }, 404);
    await env.DB.prepare("DELETE FROM tournament_invites WHERE tid = ? AND to_id = ?").bind(tid, user.id).run();
    if (!b.accept) return json({ ok: true });
    const t = await env.DB.prepare("SELECT id, kind, status, max_players, end_ts FROM tournaments WHERE id = ?").bind(tid).first();
    if (!t || t.end_ts <= now || (t.kind === "duel" && t.status !== "open")) return json({ error: "closed" }, 409);
    const n = await env.DB.prepare("SELECT COUNT(*) AS n FROM tournament_players WHERE tid = ?").bind(tid).first("n");
    if (n >= t.max_players) return json({ error: "full" }, 409);
    await env.DB.prepare("INSERT OR IGNORE INTO tournament_players (tid, user_id, joined) VALUES (?,?,?)").bind(tid, user.id, now).run();
    await autoStartIfFull(env, tid, h, user.id);
    return json({ ok: true, id: tid });
  }

  return json({ error: "not_found" }, 404);
}

