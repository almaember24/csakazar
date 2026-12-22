import { DurableObject } from "cloudflare:workers";
const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const makeCode = () => Array.from(crypto.getRandomValues(new Uint8Array(10)), x => alphabet[x % alphabet.length]).join("");
const makeToken = () => Array.from(crypto.getRandomValues(new Uint8Array(32)), x => x.toString(16).padStart(2, "0")).join("");
const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8", "access-control-allow-origin": "*", "cache-control": "no-store" } });
const tx = (ws, d) => ws.send(JSON.stringify(d));
const info = ws => ws.deserializeAttachment();

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }
  async createRoom(hostToken) {
    if (await this.ctx.storage.get("room")) return false;
    const expiresAt = Date.now() + 7200000;
    await this.ctx.storage.put("room", { hostToken, expiresAt });
    await this.ctx.storage.setAlarm(expiresAt);
    return true;
  }
  async fetch(request) {
    if (request.headers.get("Upgrade") !== "websocket") return new Response("WebSocket upgrade required", { status: 426 });
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ id: crypto.randomUUID(), role: "pending" });
    return new Response(null, { status: 101, webSocket: client });
  }
  others(ws) { return this.ctx.getWebSockets().filter(s => s !== ws && s.readyState === WebSocket.OPEN); }
  reject(ws, error, code = 1008) { tx(ws, { type: "error", error }); ws.close(code, error); }
  async webSocketMessage(ws, message) {
    if (typeof message !== "string" || message.length > 32768) return tx(ws, { type: "error", error: "invalid_message" });
    let data;
    try { data = JSON.parse(message); } catch { return tx(ws, { type: "error", error: "invalid_json" }); }
    const a = info(ws);
    if (a.role === "pending") {
      if (data?.type !== "hello" || !["host", "client"].includes(data.role)) return this.reject(ws, "hello_required");
      const room = await this.ctx.storage.get("room");
      if (!room || room.expiresAt < Date.now()) return this.reject(ws, "room_not_found_or_expired");
      const peers = this.others(ws);
      const host = peers.find(s => info(s).role === "host");
      if (data.role === "host" && (data.token !== room.hostToken || host)) return this.reject(ws, "host_auth_failed");
      if (data.role === "client" && (!host || peers.filter(s => info(s).role !== "pending").length >= 8)) return this.reject(ws, "room_full_or_host_offline", 1013);
      a.role = data.role;
      ws.serializeAttachment(a);
      tx(ws, { type: "joined", peerId: a.id, role: a.role, hostPeerId: host && info(host).id });
      if (a.role === "client") tx(host, { type: "peer-joined", peerId: a.id });
      else for (const p of peers) if (info(p).role === "client") tx(ws, { type: "peer-joined", peerId: info(p).id });
      return;
    }
    if (data?.type === "signal" && ["offer", "answer", "ice"].includes(data.signalType)) {
      const target = this.others(ws).find(s => info(s).id === data.to);
      // csillag topológia: a jelzés egyik vége mindig a host
      if (!target || (a.role !== "host" && info(target).role !== "host")) return tx(ws, { type: "error", error: "peer_not_found", peerId: data.to });
      return tx(target, { type: "signal", from: a.id, signalType: data.signalType, payload: data.payload });
    }
    if (data?.type === "leave") return ws.close(1000, "left room");
    tx(ws, { type: "error", error: "unsupported_message" });
  }
  async webSocketClose(ws) {
    const a = info(ws);
    if (!a || a.role === "pending") return;
    for (const p of this.others(ws)) tx(p, { type: "peer-left", peerId: a.id });
  }
  async webSocketError(ws) { try { ws.close(1011, "websocket error"); } catch {} }
  async alarm() {
    for (const ws of this.ctx.getWebSockets()) { try { ws.close(1001, "room expired"); } catch {} }
    await this.ctx.storage.deleteAll();
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-methods": "GET,POST,OPTIONS", "access-control-allow-headers": "content-type" } });
    if (url.pathname === "/health") return json({ ok: true, service: "atlas-ar-network", version: "0.3.0", transport: "signaling" });
    if (url.pathname === "/rooms" && request.method === "POST") {
      const code = makeCode(), hostToken = makeToken();
      if (!await env.ROOMS.getByName(code).createRoom(hostToken)) return json({ error: "room_collision_retry" }, 503);
      return json({ roomCode: code, hostToken, websocketUrl: (url.protocol === "https:" ? "wss://" : "ws://") + url.host + "/rooms/" + code + "/ws", expiresInSeconds: 7200 }, 201);
    }
    const m = url.pathname.match(/^\/rooms\/([A-HJ-NP-Z2-9]{10})\/ws$/);
    if (m && request.method === "GET") return env.ROOMS.getByName(m[1]).fetch(request);
    return json({ error: "not_found" }, 404);
  }
};
