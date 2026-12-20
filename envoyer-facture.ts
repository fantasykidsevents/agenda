import { createClient } from "npm:@supabase/supabase-js@2";
import nodemailer from "npm:nodemailer@6.9.16";
import { Buffer } from "node:buffer";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (error: string, status = 400) => Response.json({error}, {status, headers});
const env = (key: string) => Deno.env.get(key) || "";
const APP_URL = env("APP_URL").replace(/\/+$/, "");
const esc = (s: string) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c] || ""));
function habillageMailClient(titre:string,message:string){
  const logo=(APP_URL||"https://fantasykidsevents.github.io/agenda")+"/logo.png";
  const paragraphes=String(message||"").trim().split(/\n\s*\n/).map(t=>'<p style="font-size:16px;line-height:1.65;margin:0 0 17px;color:#332744">'+esc(t).replace(/\n/g,"<br>")+"</p>").join("");
  return '<table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background:#f6f1fb;font-family:Arial,sans-serif"><tr><td align="center" style="padding:18px 8px"><table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:540px;background:#ffffff;border:1px solid #e6d9f3;border-radius:16px;overflow:hidden"><tr><td style="height:6px;background:#a020ff;background-image:linear-gradient(90deg,#00b4ff,#a020ff,#d63fd0,#ff7f9f);font-size:1px">&nbsp;</td></tr><tr><td align="center" style="padding:25px 20px 20px;background:#fbf8ff"><img src="'+esc(logo)+'" width="170" alt="Fantasy Kids Events" style="display:block;width:170px;max-width:85%;height:auto;margin:0 auto 15px"><p style="margin:0 0 8px;color:#8a48b3;font-size:12px;letter-spacing:1.4px;font-weight:bold;text-transform:uppercase">Fantasy Kids Events</p><h1 style="font-size:24px;line-height:1.3;color:#4e2576;margin:0;font-weight:bold">'+esc(titre)+'</h1></td></tr><tr><td style="padding:25px 22px 10px">'+paragraphes+'</td></tr><tr><td align="center" style="background:#f8f2ff;border-top:1px solid #e9dcf4;padding:18px 15px"><p style="font-size:13px;color:#71469b;margin:0 0 7px">✦ Là où les rêves d’enfants prennent vie ✦</p><a href="https://www.fantasykidsevents.be" style="font-size:13px;color:#643496;text-decoration:underline">www.fantasykidsevents.be</a></td></tr></table></td></tr></table>';
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", {headers});
  if (req.method !== "POST") return reply("POST requis", 405);
  const Authorization = req.headers.get("Authorization") || "";
  if (!Authorization.startsWith("Bearer ")) return reply("Connexion requise",401);
  try {
    const db = createClient(env("SUPABASE_URL"), env("SUPABASE_ANON_KEY"), {
      global: {headers: {Authorization}}, auth: {persistSession:false}
    });
    const auth = await db.auth.getUser(Authorization.slice(7));
    if (!auth.data.user) return reply("Reconnecte-toi à Fantasy.",401);
    if ((await db.rpc("fk_factures_est_responsable")).data !== true)
      return reply("Accès réservé aux responsables.",403);
    const {id,to,numero} = await req.json();
    if (typeof id !== "string" || !/^[0-9a-f-]{36}$/i.test(id) ||
        typeof to !== "string" || to.length > 254 || !/^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/i.test(to))
      return reply("Vérifie la facture et l’adresse du destinataire.");
    const {data: row} = await db.from("factures_fantasy")
      .select("id,numero,statut,contenu,created_at").eq("id",id).single();
    if (!row?.numero || row.numero !== numero || !["emise","payee"].includes(row.statut))
      return reply("Sélectionne une facture déjà émise.");
    const year = row.contenu?.date_emission?.match(/^\d{4}/)?.[0] ||
      numero.match(/\b\d{4}\b/)?.[0] || row.created_at.slice(0,4);
    const bucket = db.storage.from("fantasy-facturation");
    let pdf = await bucket.download("factures/"+year+"/"+row.id+".pdf");
    if (pdf.error && /not found|does not exist|404/i.test(pdf.error.message+" "+(pdf.error as any).statusCode))
      pdf = await bucket.download("factures/"+row.id+".pdf");
    if (!pdf.data?.size || await pdf.data.slice(0,5).text() !== "%PDF-")
      return reply("Copie originale indisponible. Vérifie « Copie PDF originale » avant l’envoi.");
    const user = env("GMAIL_USER"), pass = env("GMAIL_APP_PASSWORD").replace(/\s/g,"");
    if (!user || !pass) return reply("Compte Gmail professionnel indisponible.",503);
    const transport = nodemailer.createTransport({host:"smtp.gmail.com", port:465, secure:true,
      auth:{user,pass},connectionTimeout:15000,socketTimeout:30000});
    const text = "Bonjour,\n\nUn grand merci d’avoir fait appel à notre équipe pour votre événement ! ✨\n\nVous trouverez en pièce jointe votre facture "+numero+". Si vous avez la moindre question, répondez simplement à ce mail, je vous aiderai avec plaisir.\n\nAu plaisir de partager de nouveaux moments magiques avec vous !\n\nBelle journée,\n\nJordan Mahin\nFantasy Kids Events";
    const result = await transport.sendMail({
      from:'"Fantasy Kids Events" <'+user+'>', to,
      subject:"Votre facture "+numero+" – Fantasy Kids Events",
      text,
      html:habillageMailClient("Votre facture "+numero,text),
      attachments:[{filename:"Facture-"+numero.replace(/[^\w.-]/g,"-")+".pdf",
        contentType:"application/pdf",content:Buffer.from(await pdf.data.arrayBuffer())}]
    });
    if (!result.accepted?.length) return reply("Envoi refusé par Gmail.",502);
    // Un échec du journal ne doit jamais provoquer un second envoi.
    let journal = false;
    try {
      const admin = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), {auth:{persistSession:false}});
      const log = await admin.from("fantasy_emails_journal").insert({
        canal:"client", fournisseur:"gmail", destinataire:to, statut:"accepte",
        sujet:"Votre facture "+row.numero+" – Fantasy Kids Events",
        identifiant_fournisseur:String(result.messageId || "").slice(0,120) || null
      });
      journal = !log.error;
    } catch { /* Gmail a déjà accepté la facture. */ }
    return Response.json({ok:true,journal},{headers});
  } catch {
    return reply("Envoi non confirmé. Vérifie les messages envoyés dans Gmail avant de réessayer.",502);
  }
});
