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
    const result = await transport.sendMail({
      from:'"Fantasy Kids Events" <'+user+'>', to,
      subject:"Votre facture "+numero+" – Fantasy Kids Events",
      text:"Bonjour,\n\nUn grand merci d’avoir fait appel à notre équipe pour votre événement ! ✨\n\nVous trouverez en pièce jointe votre facture "+numero+". Si vous avez la moindre question, répondez simplement à ce mail, je vous aiderai avec plaisir.\n\nAu plaisir de partager de nouveaux moments magiques avec vous !\n\nBelle journée,\n\nJordan Mahin\nFantasy Kids Events",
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
