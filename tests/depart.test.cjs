const test=require("node:test");
const assert=require("node:assert/strict");
const html=require("node:fs").readFileSync(require("node:path").join(__dirname,"../index.html"),"utf8");
const {heureDepartFantasy,montrerDepart}=new Function("reglages","routeEntre",`
const pad=n=>String(n).padStart(2,"0"),todayISO=()=>"2026-01-01",estNM=()=>false;
const document={createElement:()=>({setAttribute(){}})};
${html.match(/const minOf = .*?;/)[0]}
${html.match(/const hm = \(m\) => .*?;/)[0]}
${html.slice(html.indexOf("function heureDepartFantasy"),html.indexOf("const cacheRoute ="))}
return {heureDepartFantasy,montrerDepart}`)({fantasy_adresse:"Fantasy"},async (a,b)=>{
 assert.deepEqual([a,b],["Fantasy","Client"]);return {min:30};
});
test("Départ commun depuis Fantasy, même avec des horaires individuels",async()=>{
 const zone={replaceChildren(){this.line=null},append(l){this.line=l}};
 const ev={date:"2027-02-07",statut:"confirme",type_evenement:"animation",heure_debut:"15:00",adresse:"Client",equipe_detail:'[{"debut":"13:30"}]'};
 await montrerDepart(zone,ev);
 assert.match(zone.line.innerHTML,/14h10/);
 await montrerDepart(zone,{...ev,adresse:""});
 assert.match(zone.line.textContent,/manquante/);
 for(const statut of ["en_attente","annule"]){
   await montrerDepart(zone,{...ev,statut});assert.equal(zone.line,null);
 }
});
test("Marge arrondie vers le haut et départ la veille",()=>{
 assert.equal(heureDepartFantasy("00:20",30).heure,"23h30 la veille");
 assert.equal(heureDepartFantasy("15:00:00",21).marge,19);
 assert.equal(heureDepartFantasy("",20),null);
});
