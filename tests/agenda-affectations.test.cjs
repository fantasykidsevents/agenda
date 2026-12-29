const assert=require("node:assert/strict");
const test=require("node:test");
const html=require("node:fs").readFileSync(require("node:path").join(__dirname,"../index.html"),"utf8");
const part=(a,b)=>html.slice(html.indexOf(a),html.indexOf(b,html.indexOf(a)));
const normName=s=>String(s||"").toLowerCase().trim();
const visible=new Function("normName","mePrenom","isResp","isGest",`
const anticipationActive=()=>false;
${part("const animsFull =","const anims =")}
${html.match(/const anims = .*?;/)[0]}
${part("const jeVoisEv =", "function isResp()")}
return jeVoisEv;`);
const kpop={date:"2027-02-14",type_evenement:"evenement",statut:"confirme",animateurs:"Nora (Bar), Aude (Bar)"};
test("La proposition seule ne donne pas accès à la date",()=>{
 const voir=(nom,resp=false,gest=false)=>visible(normName,()=>nom,()=>resp,()=>gest);
 assert.equal(voir("Aude")(kpop),true);
 for(const statut of ["en_attente","annule",null])for(const type_evenement of ["animation","evenement"])assert.equal(voir("Aude")({...kpop,statut,type_evenement}),false);
 assert.equal(voir("Aud")(kpop),false);
 assert.equal(voir("Léa")(kpop),false);
 assert.equal(voir("Aude")({...kpop,animateurs:"Nora (Bar)"}),false);
 assert.equal(voir("Jordan",true)(kpop),true);
 assert.equal(voir("Gestion",false,true)(kpop),true);
 assert.equal(voir("")(kpop),false);
});
test("Avertissement ciblé si une place au bar est prise",()=>{
 const postes=new Function("normName",part("const parseTeam =","function estRoleCostume")+part("function rolesRenforces(","function configOffres(")+"return rolesRenforces")(normName);
 assert.deepEqual([...postes({animateurs:"Nora (Bar)"},kpop)],["bar"]);
 assert.equal(postes(kpop,kpop).size,0);
 assert.equal(postes(kpop,{animateurs:"Nora (Bar)"}).size,0);
});
test("Calendrier téléphone : uniquement les affectations confirmées",()=>{
 const source=require("node:module").stripTypeScriptTypes(require("node:fs").readFileSync(require("node:path").join(__dirname,"../calendrier-index.ts"),"utf8"));
 const filtre=new Function("membre","evs","resp",source.slice(source.indexOf("const norm ="),source.indexOf("Deno.serve("))+source.slice(source.indexOf("const moi ="),source.indexOf("const L ="))+"return liste");
 const exemples=[kpop,{...kpop,statut:"en_attente"},{...kpop,animateurs:"Autre (Bar)"}];
 assert.deepEqual(filtre({prenom:"Aude"},exemples,false),[kpop]);
 assert.deepEqual(filtre({prenom:"Léa"},exemples,false),[]);
 assert.deepEqual(filtre({prenom:"Jordan"},exemples,true),exemples);
});
