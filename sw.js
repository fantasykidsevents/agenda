// Service worker : permet l'installation et l'ouverture hors connexion.
// Stratégie « réseau d'abord » : on prend toujours la version la plus
// récente, et on retombe sur le cache si pas de réseau.
const CACHE = "fk-agenda-v242-anticipations";
const FICHIERS = [
  "./", "./index.html", "./dark-mode-fixes.css", "./fiche-onglets.js", "./gestion-bilans.js", "./suivi-fantasy.js", "./devis.html", "./anticipation.html", "./attente.html", "./factures.html", "./factures-pdf.js", "./factures-fond-magique.jpg", "./config.js", "./manifest.json",
  "./icon-192.png", "./icon-512.png", "./apple-touch-icon.png", "./logo.png", "./nuit-magique.png",
  "./lumi-jour.webp", "./lumio-jour.webp", "./lumi-matin.webp", "./lumi-danse.webp", "./lumi-soir.webp", "./lumi-nuit.webp",
  "./lumi-anniversaire.webp", "./lumi-elsa.webp", "./lumi-mira.webp",
  "./fantasy-match-chapitre2-glossy.png", "./fantasy-bubble.html", "./fantasy-bubble.css?v=iphone-9", "./fantasy-bubble.js?v=duree-8", "./fantasy-bubble-logo.svg", "./fantasy-bubble-logo.svg?v=royal-2", "./fantasy-bubble-ornaments.svg", "./fantasy-bubble-chest.svg", "./lumi-costumes/merlin.webp",
  "./fantasy-match.html?v=fluide-17", "./fantasy-match-adventure.css?v=fluide-17", "./fantasy-match.js?v=stable-ios-18", "./fantasy-match-premium.css?v=joyaux-13", "./mes-jeux.html", "./fantasy-potions.html", "./fantasy-potions.css?v=visuels-20261125-2",
  "./fantasy-potions-enchanted.css?v=atelier-20261125-4", "./fantasy-potions-enchanted.js?v=atelier-20261125-4",
  "./fp-atelier.svg", "./fp-jardin.svg", "./fp-cristaux.svg", "./fp-etoiles.svg", "./fp-sortileges.svg", "./fp-couronne.svg", "./fp-lumi-accueil.svg", "./fp-lumi-alchimiste.svg", "./fp-lumi-reflexion.svg", "./fp-lumi-indice.svg", "./fp-lumi-victoire.svg", "./fp-lumi-cadeau.svg",
  "./fantasy-potions-logo-glossy.webp", "./fantasy-potions-logo-glossy.webp?v=20261125", "./fantasy-match-logo.webp", "./fantasy-potions-atelier.svg", "./fantasy-potions-victory.svg", "./fantasy-match-worlds-15-sprite.webp",
];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FICHIERS.map(path => new Request(path, {cache:"reload"})))));
  self.skipWaiting();
});

self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches.keys().then((cles) =>
      Promise.all(cles.filter((k) => k.startsWith("fk-agenda-") && k !== CACHE).map((k) => caches.delete(k)))
    )
  );
  self.clients.claim();
});

// Les images d'identité doivent avoir une signature PNG ou WebP valide.
async function imageIdentiteValide(rep, png) {
  if (!rep || !rep.ok) return false;
  const octets = new Uint8Array(await rep.clone().arrayBuffer());
  const signature = (debut, taille) => String.fromCharCode(...octets.slice(debut, debut + taille));
  return png ? signature(0, 8) === "\x89PNG\r\n\x1a\n" : signature(0, 4) === "RIFF" && signature(8, 4) === "WEBP";
}
async function chargerImageIdentite(req, chemin) {
  const png = chemin === "logo.png";
  let rep = await fetch(req, {cache:"no-store"}).catch(() => null);
  if (!await imageIdentiteValide(rep, png)) {
    const copie = await caches.match(req);
    if (await imageIdentiteValide(copie, png)) return copie;
    rep = await fetch("https://raw.githubusercontent.com/fantasykidsevents/agenda/main/" + chemin, {credentials:"omit", referrerPolicy:"no-referrer"});
    if (!await imageIdentiteValide(rep, png)) return Response.error();
    rep = new Response(await rep.arrayBuffer(), {headers:{"Content-Type": png ? "image/png" : "image/webp"}});
  }
  await caches.open(CACHE).then(c => c.put(req, rep.clone())).catch(() => {});
  return rep;
}

self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  const image = /^\/agenda\/(logo\.png|persos\/[\w-]+\.webp)$/.exec(url.pathname);
  if (e.request.method === "GET" && url.origin === self.location.origin && image) {
    e.respondWith(chargerImageIdentite(e.request, image[1]));
    return;
  }
  // fichiers de l'app + bibliothèques/polices externes : copie gardée pour le hors-ligne
  const externe = /(^|\.)(cdn\.jsdelivr\.net|fonts\.googleapis\.com|fonts\.gstatic\.com)$/.test(url.hostname);
  // Photos de produits : les garder hors ligne après un premier affichage.
  const photoProduit = url.hostname.endsWith(".supabase.co") && url.pathname.startsWith("/storage/v1/object/public/chat/caisse-produits/");
  if (e.request.method !== "GET" || (url.origin !== self.location.origin && !externe && !photoProduit)) return;
  if (/tesseract|pdf\.worker|pdfjs|traineddata/i.test(url.href)) return;   // gros fichiers de lecture de tickets : pas en cache
  e.respondWith(
    fetch(e.request, { cache: url.origin === self.location.origin ? "no-store" : "default" })
      .then((rep) => {
        // Ne jamais enregistrer une erreur réseau comme une ressource valide.
        if (rep.ok || rep.type === "opaque") {
          const copie = rep.clone();
          e.waitUntil(caches.open(CACHE).then((c) => c.put(e.request, copie)).catch(() => {}));
        }
        return rep;
      })
      .catch(async () => {
        const cached = await caches.match(e.request);
        if (cached) return cached;
        if (url.origin === self.location.origin && /\/fantasy-potions\.html$/.test(url.pathname) && e.request.mode === "navigate") {
          const page = await caches.match("./fantasy-potions.html");
          if (page) return page;
        }
        if (e.request.mode === "navigate") return (await caches.match("./index.html")) || Response.error();
        return Response.error();
      })
  );
});

// ---------- Notifications ----------
// 🔴 Pastille sur l'icône de l'app = nombre de notifications pas encore lues (iPhone 16.4+, Android, ordinateur)
async function majPastille() {
  try {
    const n = (await self.registration.getNotifications()).length;
    if (self.navigator.setAppBadge) n ? await self.navigator.setAppBadge(n) : await self.navigator.clearAppBadge();
  } catch (_) {}
}
self.addEventListener("push", (e) => {
  let d = {};
  try { d = e.data.json(); } catch (_) { d = { title: "Fantasy Kids Events", body: e.data ? e.data.text() : "" }; }
  const son = String(d.tag || "").startsWith("chat-") ? "message" : "notif";
  e.waitUntil((async () => {
    // app ouverte et visible : on joue le son magique dedans
    const wins = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    wins.forEach((w) => w.postMessage({ son, notif: true }));
    await self.registration.showNotification(d.title || "Fantasy Kids Events", {
      body: d.body || "",
      icon: "icon-192.png",
      badge: "icon-192.png",
      tag: d.tag,
      renotify: !!d.tag,
      vibrate: son === "message" ? [60, 40, 60] : [80, 50, 80, 50, 220],   // vibration « Fantasy » (Android)
      data: { url: d.url || "./" },
    });
    await majPastille();
  })());
});

self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  majPastille();
  const url = new URL(e.notification.data?.url || "./", self.registration.scope);
  if (e.notification.tag?.startsWith("paie-")) url.searchParams.set("vue", "gains");
  const ev = url.searchParams.get("ev");
  const signal = url.searchParams.get("signal") === "1";
  const chat = url.searchParams.get("chat");
  const costumes = url.searchParams.get("costumes") === "1";
  const tenue = url.searchParams.get("tenue");
  const checklist = url.searchParams.get("checklist") === "1";
  const vue = url.searchParams.get("vue");
  e.waitUntil((async () => {
    const wins = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const w of wins) {
      if (["gains","repas"].includes(vue) && !["./", "index.html"].some(path => new URL(path, self.registration.scope).pathname === new URL(w.url).pathname)) continue;
      if (w.url.startsWith(self.registration.scope)) {
        await w.focus();
        if (ev || chat || costumes || tenue || checklist || vue) w.postMessage({ ev, signal, chat, costumes, tenue, checklist, vue });
        return;
      }
    }
    return self.clients.openWindow(url.href);
  })());
});
