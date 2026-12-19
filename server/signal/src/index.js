// CardBrawl-ын WebRTC танилцуулагч (signaling).
// Тоглоомын өгөгдөл энд дамждаггүй: хоёр хөтөч offer/answer, ICE candidate-аа энэ WebSocket-оор
// солилцоод цааш шууд (peer-to-peer) холбогдоно. Өрөө бүр нэг Durable Object (host + нэг guest).
//   GET /ws?room=ABC234&role=host|join   (WebSocket)
// Сервер → тоглогч: {"t":"peer"} (guest ирлээ, host-д), {"t":"left"}, {"t":"error","msg":"taken|no_room|full"}
// Бусад текст мессежийг нөгөө тал руу хэвээр дамжуулна.

const ROOM_RE = /^[A-Z2-9]{4,8}$/;
const MAX_MSG = 16384;

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname !== "/ws") {
      return new Response("CardBrawl signaling", { status: 200 });
    }
    if (req.headers.get("Upgrade") !== "websocket") {
      return new Response("WebSocket хэрэгтэй", { status: 426 });
    }
    const room = (url.searchParams.get("room") || "").toUpperCase();
    const role = url.searchParams.get("role");
    if (!ROOM_RE.test(room) || (role !== "host" && role !== "join")) {
      return new Response("bad request", { status: 400 });
    }
    return env.ROOMS.get(env.ROOMS.idFromName(room)).fetch(req);
  },
};

export class Room {
  constructor(state, env) {
    this.host = null;
    this.guest = null;
  }

  async fetch(req) {
    const role = new URL(req.url).searchParams.get("role");
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    const refuse = (msg) => {
      send(ws, { t: "error", msg });
      ws.close(4000, msg);
      return new Response(null, { status: 101, webSocket: client });
    };
    if (role === "host") {
      if (this.host) return refuse("taken");
      this.host = ws;
    } else {
      if (!this.host) return refuse("no_room");
      if (this.guest) return refuse("full");
      this.guest = ws;
      send(this.host, { t: "peer" });
    }
    ws.addEventListener("message", (ev) => {
      if (typeof ev.data !== "string" || ev.data.length > MAX_MSG) return;
      const other = ws === this.host ? this.guest : this.host;
      if (other) {
        try { other.send(ev.data); } catch (e) {}
      }
    });
    const gone = () => {
      if (ws === this.host) {
        this.host = null;
        if (this.guest) {
          send(this.guest, { t: "left" });
          this.guest = null;
        }
      } else if (ws === this.guest) {
        this.guest = null;
        if (this.host) send(this.host, { t: "left" });
      }
    };
    ws.addEventListener("close", gone);
    ws.addEventListener("error", gone);
    return new Response(null, { status: 101, webSocket: client });
  }
}

function send(ws, obj) {
  try { ws.send(JSON.stringify(obj)); } catch (e) {}
}
