// Fonction « calendrier » : flux iCal personnel (iPhone, Google Agenda, Outlook…)
// À déployer avec « Verify JWT » DÉSACTIVÉ (le lien contient un jeton secret personnel).
import { createClient } from "npm:@supabase/supabase-js@2";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const norm = (s: string) => (s || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
const esc = (s: string) => String(s ?? "").replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\r?\n/g, "\\n");
const plie = (l: string) => { const out = []; let x = l; while (new TextEncoder().encode(x).length > 73) { let n = 73; while (new TextEncoder().encode(x.slice(0, n)).length > 73) n--; out.push(x.slice(0, n)); x = " " + x.slice(n); } out.push(x); return out.join("\r\n"); };
const d8 = (d: string) => d.replace(/-/g, "");
const hm = (t: string) => (t || "").slice(0, 5).replace(":", "") + "00";
const plus = (d: string, t: string, min: number) => {
  const [y, mo, j] = d.split("-").map(Number), [h, m] = t.slice(0, 5).split(":").map(Number);
  const x = new Date(Date.UTC(y, mo - 1, j, h, m + min));
  return `${x.getUTCFullYear()}${String(x.getUTCMonth() + 1).padStart(2, "0")}${String(x.getUTCDate()).padStart(2, "0")}T${String(x.getUTCHours()).padStart(2, "0")}${String(x.getUTCMinutes()).padStart(2, "0")}00`;
};
const equipe = (s: string) => String(s || "").split(",").map((x) => x.trim()).filter(Boolean).map((x) => { const m = x.match(/^(.*?)\s*\((.*)\)\s*$/); return m ? { nom: m[1].trim(), role: m[2].trim() } : { nom: x, role: "" }; });

Deno.serve(async (req) => {
  const t = new URL(req.url).searchParams.get("t") || "";
  if (t.length < 20) return new Response("Lien invalide", { status: 404 });
  const { data: jeton } = await sb.from("calendrier_jetons").select("email").eq("token", t).maybeSingle();
  if (!jeton) return new Response("Lien invalide ou remplacé", { status: 404 });
  const { data: membre } = await sb.from("equipe").select("prenom,responsable").ilike("email", jeton.email).maybeSingle();
  if (!membre) return new Response("Compte indisponible", {status:403});
  const resp = !!membre.responsable;
  const depuis = new Date(Date.now() - 60 * 864e5).toISOString().slice(0, 10);
  const { data: evs } = await sb.from("evenements").select("*").gte("date", depuis).neq("statut", "annule").order("date");
  const moi = norm(membre?.prenom || "");
  const liste = (evs || []).filter((e) => resp || (moi && ['confirme','termine'].includes(e.statut) && equipe(e.animateurs).some((p) => norm(p.nom) === moi)));

  const L = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Fantasy Kids Events//Agenda//FR", "CALSCALE:GREGORIAN", "METHOD:PUBLISH",
    `X-WR-CALNAME:${resp ? "Fantasy Kids Events" : "Fantasy – mes animations"}`, "X-WR-TIMEZONE:Europe/Brussels", "REFRESH-INTERVAL;VALUE=DURATION:PT1H", "X-PUBLISHED-TTL:PT1H",
    "BEGIN:VTIMEZONE", "TZID:Europe/Brussels",
    "BEGIN:DAYLIGHT", "TZOFFSETFROM:+0100", "TZOFFSETTO:+0200", "TZNAME:CEST", "DTSTART:19700329T020000", "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU", "END:DAYLIGHT",
    "BEGIN:STANDARD", "TZOFFSETFROM:+0200", "TZOFFSETTO:+0100", "TZNAME:CET", "DTSTART:19701025T030000", "RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU", "END:STANDARD",
    "END:VTIMEZONE"];
  const stamp = new Date().toISOString().replace(/[-:]/g, "").slice(0, 15) + "Z";
  for (const e of liste) {
    const eq = equipe(e.animateurs), lui = eq.find((p) => norm(p.nom) === moi);
    let det: any = null; try { det = JSON.parse(e.equipe_detail || "[]").find((x: any) => norm(x.prenom) === moi); } catch (_) { /* */ }
    const debut = (!resp && det?.debut) || e.heure_debut, fin = (!resp && det?.fin) || e.heure_fin;
    const titre = `${e.type_evenement === "evenement" ? "🎪 " : "🪄 "}${e.titre || e.enfant || "Animation"}${!resp && lui?.role ? ` (${lui.role === "acc" ? "accompagnateur" : lui.role})` : ""}${e.statut === "en_attente" ? " – à confirmer" : ""}`;
    const desc = [e.theme ? `✨ ${e.theme}` : "", eq.length ? `👥 ${eq.map((p) => p.nom + (p.role ? ` (${p.role})` : "")).join(", ")}` : "",
      e.parent || e.telephone ? `👤 ${e.parent || ""} ${e.telephone || ""}`.trim() : "", e.enfant ? `🎂 ${e.enfant}${e.age ? `, ${e.age} ans` : ""}` : "",
      e.notes ? `📝 ${e.notes}` : "", "Détails dans l'app Fantasy ✨"].filter(Boolean).join("\n");
    L.push("BEGIN:VEVENT", `UID:${e.id}@fantasy-kids-events`, `DTSTAMP:${stamp}`);
    if (debut) {
      L.push(`DTSTART;TZID=Europe/Brussels:${d8(e.date)}T${hm(debut)}`);
      L.push(`DTEND;TZID=Europe/Brussels:${fin && fin > debut ? d8(e.date) + "T" + hm(fin) : plus(e.date, debut, 90)}`);
    } else {
      const lend = new Date(Date.UTC(+e.date.slice(0, 4), +e.date.slice(5, 7) - 1, +e.date.slice(8, 10) + 1)).toISOString().slice(0, 10);
      L.push(`DTSTART;VALUE=DATE:${d8(e.date)}`, `DTEND;VALUE=DATE:${d8(lend)}`);
    }
    L.push(plie(`SUMMARY:${esc(titre)}`));
    if (e.adresse) L.push(plie(`LOCATION:${esc(e.adresse)}`));
    L.push(plie(`DESCRIPTION:${esc(desc)}`), `STATUS:${e.statut === "en_attente" ? "TENTATIVE" : "CONFIRMED"}`, "END:VEVENT");
  }
  L.push("END:VCALENDAR");
  return new Response(L.join("\r\n") + "\r\n", { headers: { "Content-Type": "text/calendar; charset=utf-8", "Cache-Control": "no-cache, max-age=0" } });
});

