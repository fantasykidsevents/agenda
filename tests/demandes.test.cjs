const {test}=require('node:test');
const assert=require('node:assert/strict');
const html=require('node:fs').readFileSync(require('node:path').join(__dirname,'..','index.html'),'utf8');
function section(a,b){
  const i=html.indexOf(a),j=html.indexOf(b,i);
  assert.ok(i>=0&&j>i,a);
  return html.slice(i,j);
}
const {carteClient,ligneClient,verbeCC,dossiersClients}=new Function(`
  const estClient=e=>e.type_evenement==="animation",estEvenementInterne=()=>false;
  const normName=s=>s.toLowerCase(),ROLES_EVT=[],offreNom=id=>id,todayISO=()=>"2026-12-27";
  const badgesOptionsClient=()=>"",persoImg=String,fmtLong=String,communeOffre=String,esc=s=>String(s).replaceAll("<","&lt;"),optTexte=()=>"",fkRelancesManuelles=new Map();
  const personnageAnticipe=e=>e.options.personnages_client,anticipationActive=e=>!!e.anticipation,suivisAnticipes=new Map(),anticipationsDisponibles=true;
  const demandeSansReponse=e=>e.suivi_client?.etat==="cloture";
  ${section("const estDemandeTest =","const moisDe =")}
  ${section("const parseTeam =","let picked = []")}
  ${section("function cleSupplement(theme)","function remunerationRole")}
  ${section("function personnagesNonAttribues","document.addEventListener")}
  ${section("function verbeCC(","function renderCentreControle")}
  ${section("const actionsClients=","const panneauClients=")}
  return {carteClient,ligneClient,verbeCC,dossiersClients};
`)();
const base={id:"1",type_evenement:"animation",parent:"Martin",enfant:"Lise",theme:"Magic",source:"site",
  created_at:"2026-12-26T06:00:00Z",date:"2027-02-07",heure_debut:"13:00",statut:"en_attente",options:{personnages_client:"Elsa"}};
const maintenant=Date.parse("2026-12-27T12:00:00Z");
const carte=(e={},d={},f=[])=>carteClient({...base,...e},d,f,maintenant);
const offre=(etat,role="Elsa",membre="Léa")=>({jour:base.date,role,etat:etat==="acceptée"?"attribuée":"ouverte",
  tours:[{etat,membre,propose_le:"2026-12-27T09:00:00Z"}]});
const devis={envoye_le:"2026-12-27T08:00:00Z",cycle:"v2"};
test("Wix, retard, anticipations et exclusions",()=>{
  assert.equal(carte().etape,1);
  assert.match(ligneClient(carte()),/dc-retard/);
  assert.match(ligneClient(carte()),/Le client attend depuis 30 h/);
  assert.match(ligneClient(carte()),/Proposer la date/);
  assert.equal(carte({parent:"Mahin"}),null);
  assert.equal(carte({titre:"Test Wix"}),null);
});
test("Les relances automatiques ne créent aucune tâche ni alerte avant reconfirmation",()=>{
  for(const date of ["2027-06-05","2027-06-20","2027-07-17"]){
    const e={date,anticipation:{statut:"anticipee",ouverture_envoyee_le:null}};
    assert.equal(carte(e),null);
    assert.equal(carte(e,{},[offre("attente")]),null);
  }
  for(const statut of ["anticipee","sans_reponse","abandonnee"])
    assert.equal(carte({anticipation:{statut,ouverture_envoyee_le:"2026-12-24T10:00Z"}}),null);
  const anticipation={statut:"reconfirmee",reponse_le:"2026-12-27T10:00Z"};
  const active=carte({anticipation});
  assert.equal(active.etape,1);assert.equal(active.retard,0);
  assert.match(active.texte,/reconfirmé il y a 2 h/);
  assert.equal(carte({anticipation:{statut:"a_traiter",ouverture_envoyee_le:"2026-12-26T12:00Z"}}).retard,24);
});
test("L’attribution seule ou partielle ne suffit pas pour le devis",()=>{
  const e={animateurs:"Léa (Elsa)"},f=offre("acceptée");
  assert.equal(carte(e).etape,2);
  const attente=carte({}, {}, [offre("attente")]);
  assert.match(attente.texte,/Léa.*27\/12.*10:00/);
  assert.equal(attente.retard,30);
  assert.equal(carte(e,{},[f]).etape,3);
  assert.equal(carte(e,{},[f,offre("attente","acc","Marc")]).etape,2);
  assert.equal(carte({...e,animateurs:"Léa (Elsa), Marc (acc)"},{},[f]).etape,2);
  const duo={...e,options:{personnages_client:"Elsa",perso_magic:1,personnage_supplementaire:"Anna"}};
  assert.equal(carte(duo,{},[f]).etape,2);
  assert.equal(carte({...duo,animateurs:"Léa (Elsa), Zoé (Anna)"},{},[f,offre("acceptée","Anna","Zoé")]).etape,3);
  assert.match(verbeCC("Demande à traiter","addAnim"),/Proposer/);
  assert.equal(verbeCC("Demande à traiter","devisBox"),"Envoyer le devis");
});
test("Rappels, arrêt et libération de la date",()=>{
  assert.equal(carte({},devis).etape,4);
  assert.match(carte({},devis).texte,/27\/12.*28\/12.*30\/12.*31\/12/);
  assert.match(carte({ne_pas_relancer:true},devis).texte,/Rappels coupés.*31\/12/);
});
test("Réponse complète, texte protégé, puis réponse externe traitée",()=>{
  const message="Changer <la date> ?\n"+"Merci ".repeat(100);
  const mod=carte({},{...devis,reponse_client:"modification",reponse_message:message});
  assert.equal(mod.etape,5);assert.equal(mod.texte,message);assert.doesNotMatch(ligneClient(mod),/<la date>/);
  const d={...devis,devis_reponses_externes:{envoi:devis.envoye_le,note:message,recue_le:"2026-12-27T09:00Z"}};
  const ext=carte({},d);assert.equal(ext.etape,5);
  assert.equal(carte({suivi_client:{reponse_traitee:ext.reference}},d),null);
  assert.equal(carte({},{...d,envoye_le:"2026-12-27T10:00Z"}).etape,4);
});
test("Acompte après validation, sans refacturer la couronne",()=>{
  const e={statut:"confirme",acompte:95},d={...devis,accepte_le:devis.envoye_le,options_ajoutees:{couronne:1},options_montant:10};
  assert.equal(carte(e,d).etape,6);
  assert.match(carte(e,d).texte,/couronne \(\+10 €\) · acompte 95 €/);
  assert.equal(carte({...e,acompte_paye:true},d),null);
});
test("Refus, date d’expiration, recontact et réactivation",()=>{
  const refus_client={motif:"Trop cher",a_recontacter:true};
  const refus=carte({statut:"annule",refus_client});assert.equal(refus.etape,7);assert.equal(refus.texte,"Trop cher");
  assert.equal(carte({statut:"annule",refus_client:{...refus_client,recontacte_le:devis.envoye_le}}),null);
  const d={...devis,envoye_le:"2026-12-20T08:00:00Z"};
  assert.equal(carte({},d).etape,7);
  assert.equal(carte({suivi_client:{reprise_le:"2026-12-27T09:00Z"}},d).etape,1);
  assert.equal(carte({statut:"annule",suivi_client:{etat:"cloture",cloture:"2026-11-27T12:00Z"}}),null);
});
test("Actions sur place, sans envoi réel, et protection contre une fiche modifiée",async()=>{
  const e={...base},calls=[],offres=[],messages=[];
  const btn={},info={},liste={},rows=[];
  let etape=4,modifie=false;
  const sb={from:t=>({
    insert:async r=>{rows.push(r);return {}},
    update(champs){this.champs=champs;return this},
    eq(){return this},is(){return this},select(){return this},
    async maybeSingle(){if(modifie)return {data:null};Object.assign(e,this.champs);return {data:e}}
  }),functions:{invoke:async(n,{body})=>{messages.push(body);return {data:{ok:true}}}}};
  const init=new Function('$','sb','cartesClients','offreRPC','reload','ficheClient',`
    const DEMO=false,isResp=()=>true,chatMe=()=>"Responsable",confirm=()=>true,events=[];
    let cibleClient="";
    ${section('  $("dcListe").onclick=async','  // ================= Formulaire')}
  `);
  init(id=>id==='dcListe'?liste:info,sb,()=>[{e,etape}],async op=>offres.push(op),async()=>calls.push("actualiser"),(_,id)=>calls.push(id));
  const clic=async op=>{
    btn.dataset={dc:op,tour:'x'};btn.closest=()=>({dataset:{client:e.id}});
    await liste.onclick({target:{closest:s=>s==="[data-dossier]"?null:btn}});
  };
  await clic("appel");assert.equal(rows[0].canal,"Téléphone");
  await clic("couper");assert.equal(e.ne_pas_relancer,true);
  await clic("couper");await clic("rappel");assert.equal(messages[0].relance,true);
  await clic("refus");assert.equal(calls.at(-1),"refusClientZone");
  etape=2;await clic("relancer");await clic("annuler");assert.deepEqual(offres,["relancer","annuler"]);
  for(const [i,cible] of [[1,"addAnim"],[3,"devisBox"],[5,"devisBox"],[6,"acompte_paye"]]){
    etape=i;await clic("principal");assert.equal(calls.at(-1),cible);
  }
  etape=7;e.statut="annule";e.refus_client={a_recontacter:true};
  await clic("principal");assert.ok(e.refus_client.recontacte_le);assert.equal(calls.at(-1),"actualiser");
  modifie=true;await clic("reprendre");assert.equal(e.statut,"annule");assert.match(info.textContent,/changé/);
  modifie=false;await clic("reprendre");assert.equal(e.statut,"en_attente");assert.equal(e.refus_client,null);
});
test("Répertoire : retrouver les dossiers hors des tâches sans le nom ni la date",()=>{
  const items=[
    {...base,id:"f",statut:"annule",refus_animation:{motif:"Personnage indisponible",date:"2026-12-20"}},
    {...base,id:"c",statut:"annule",refus_client:{motif:"Trop cher",le:"2026-12-12"}},
    {...base,id:"a",statut:"annule",updated_at:"2026-11-20"},
    {...base,id:"v",statut:"confirme",acompte_paye:true,created_at:"2026-12-27"},
    {...base,id:"x",anticipation:{statut:"anticipee"}},
    {...base,id:"t",parent:"Test interne"}
  ];
  const r=dossiersClients(items,[],new Map(),["x","v","inconnu","f"]);
  assert.deepEqual(r.annules.map(x=>x.id),["f","c","a"]);
  assert.match(r.annules[0].action,/Refusée par Fantasy · Personnage indisponible/);
  assert.match(r.annules[1].action,/Refusée par le client/);
  assert.equal(r.nouveaux[0].id,"v");
  assert.match(r.confirmes[0].action,/Acompte reçu/);
  assert.deepEqual(r.vus.map(x=>x.id),["x","v","f"]);
  assert.equal(r.tous.length,5);
});
test("Consultations limitées à douze identifiants par compte",()=>{
  const user={id:"A"},stock=new Map();
  const {memoriserDossier,consultations}=new Function("currentUser","localStorage",`
    const DEMO=false,isResp=()=>true,estClient=()=>true,estDemandeTest=()=>false,anticipationEnVeille=()=>false;
    ${section("function cleConsultations()","function portraitClient(")}
    return {memoriserDossier,consultations};
  `)(user,{getItem:k=>stock.get(k)||null,setItem:(k,v)=>stock.set(k,v)});
  for(let id=1;id<=15;id++)memoriserDossier({...base,id});
  memoriserDossier({...base,id:8});
  assert.deepEqual(consultations(),["8","15","14","13","12","11","10","9","7","6","5","4"]);
  user.id="B";assert.deepEqual(consultations(),[]);
});
test("Wix anticipée visible à réception, toujours consultable sans fausse urgence",()=>{
  const e={...base,theme:"Superstar Experience",date:"2027-05-03",created_at:new Date().toISOString(),
    anticipation:{statut:"anticipee",date_ouverture:"2027-02-03"}};
  assert.equal(carte(e),null);
  const recu=dossiersClients([e],[],new Map(),[]);
  assert.equal(recu.nouveaux.length,1);
  assert.match(recu.nouveaux[0].action,/Relance automatique le 03\/02/);
  const ancien=dossiersClients([{...e,created_at:new Date(Date.now()-86401000).toISOString()}],[],new Map(),[]);
  assert.equal(ancien.nouveaux.length,0);
  assert.equal(ancien.tous.length,1);
});
