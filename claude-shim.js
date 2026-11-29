// Runs the app outside Claude: provides the same small `claude.use()` interface the page
// was written against, backed by Supabase (database) and the browser (identity, downloads).
// No login: each browser gets a random id + secret, saved in localStorage. The secret is what
// lets that browser edit or delete its own check-ins later.
(() => {
  const cfg = window.CHECKIN_CONFIG || {};
  const ready = cfg.SUPABASE_URL && cfg.SUPABASE_ANON_KEY && !/YOUR_/.test(cfg.SUPABASE_URL + cfg.SUPABASE_ANON_KEY);
  const sb = ready && window.supabase ? window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY) : null;

  function device() {
    const mk = () => (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(16).slice(2));
    let d = null;
    try { d = JSON.parse(localStorage.getItem("ci-device") || "null"); } catch {}
    if (!d || !d.id || !d.secret) {
      d = { id: "d_" + mk().replace(/-/g, ""), secret: mk() + mk() };
      try { localStorage.setItem("ci-device", JSON.stringify(d)); } catch {}
    }
    return d;
  }
  const me = device();
  const err = (code, message) => Object.assign(new Error(message), { code, message });
  const feeds = new Set();                                   // every open board subscription
  const refreshAll = () => feeds.forEach((f) => f());
  const toDoc = (r) => ({ id: r.id, exists: true, data: () => r.data, metadata: { fromCache: false, hasPendingWrites: false } });

  function collection(name) {
    if (name !== "checkins") throw new TypeError("Only the checkins collection exists");
    let max = 1000;
    const q = {
      limit(n) { max = n; return q; },
      onSnapshot(next, onError) {
        let stopped = false, timer = null, channel = null;
        async function pull() {
          const { data, error } = await sb.from("checkins").select("id,data,updated_at").order("updated_at", { ascending: false }).limit(max);
          if (stopped) return;
          if (error) { onError && onError(err("unavailable", error.message)); return; }
          const docs = data.map(toDoc);
          next({ docs, size: docs.length, empty: !docs.length, docChanges: () => [], metadata: { fromCache: false, hasPendingWrites: false } });
        }
        pull();
        timer = setInterval(pull, 20000);                       // refresh every 20 s
        try { channel = sb.channel("checkins-feed").on("postgres_changes", { event: "*", schema: "public", table: "checkins" }, pull).subscribe(); } catch {}
        document.addEventListener("visibilitychange", () => { if (!document.hidden) pull(); });
        feeds.add(pull);
        return () => { stopped = true; feeds.delete(pull); clearInterval(timer); if (channel) sb.removeChannel(channel); };
      },
      doc(id) {
        return {
          id,
          async set(data) {
            const { error } = await sb.rpc("save_checkin", { p_id: id, p_data: data, p_secret: me.secret });
            if (error) throw err(/size|invalid|not allowed|owner/i.test(error.message) ? "invalid_argument" : "unavailable", error.message);
            refreshAll();
          },
          async delete() {
            const { error } = await sb.rpc("delete_checkin", { p_id: id, p_secret: me.secret });
            if (error) throw err("invalid_argument", error.message);
            refreshAll();
          },
        };
      },
    };
    return q;
  }

  const db = sb ? { collection } : null;
  const user = {
    id: async () => me.id,
    can: async () => true,
    isOwner: async () => false,
    canEdit: async () => false,
    me: async () => ({ id: me.id, name: "", email: null, isOwner: false, canEdit: false }),
  };
  const downloads = {
    async save({ filename, data }) {
      const url = URL.createObjectURL(data instanceof Blob ? data : new Blob([data]));
      const a = Object.assign(document.createElement("a"), { href: url, download: filename });
      document.body.append(a); a.click(); a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 5000);
    },
  };
  // Departments and teams come from the database (admins edit them on admin.html). Returns
  // { department: [teams] } in display order, or null if the tables aren't set up yet.
  window.checkinOrg = async () => {
    if (!sb) return null;
    const [d, t] = await Promise.all([
      sb.from("departments").select("name").order("sort").order("name"),
      sb.from("teams").select("department,name").order("sort").order("name"),
    ]);
    if (d.error || t.error || !d.data.length) return null;
    const org = {};
    d.data.forEach((r) => { org[r.name] = []; });
    t.data.forEach((r) => { if (org[r.department]) org[r.department].push(r.name); });
    for (const d of Object.keys(org)) if (!org[d].length) delete org[d];   // a department needs a team to be pickable
    return Object.keys(org).length ? org : null;
  };
  window.claude = { use: async (n) => (n === "db" ? db : n === "user" ? user : n === "downloads" ? downloads : null) };
  if (!sb) console.warn("Supabase is not configured: fill in config.js");
})();
