const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {stripTypeScriptTypes}=require('node:module');
const read=f=>fs.readFileSync(require('node:path').join(__dirname,'..',f),'utf8');
const html=read('index.html'), ts=read('notifier-index.ts');
function section(src,a,b){
  const start=src.indexOf(a),end=src.indexOf(b,start);
  assert.ok(start>=0&&end>start,a);
  return src.slice(start,end);
}
const wix=stripTypeScriptTypes(section(ts,'const WIX_FORM_ID','const WIX_FORM_CONTACT_ID')+
  section(ts,'const OPTIONS_PRIX =','async function envoyerD'));
const app=new Function('normName','estRoleCostume','r2',
  section(html,'function cleSupplement','function badgesOptionsClient')+
  section(html,'const OPTIONS_FEE =','function renderPrixDetail')+
  'return {cleSupplement,supplement,remunerationRole,optTotal}')(x=>x.toLowerCase(),p=>p.role!=='acc',Number);
async function importer(champs){
  const rows=[],prix=[];
  const submission={id:'w1',createdDate:'2027-01-03',submissions:{
    date_souhaitee_6yyz11:'2027-02-07',personnage_souhaite_u2u8hh:'K-pop · Rumi',
    formule_l88xfq:'Idol Party (K-pop) · 1 h · 185 €',...champs}};
  const sb={from:table=>({
    select(){return this},eq(){return this},maybeSingle:()=>({data:{valeur:'2027-01-01'}}),
    upsert(){},single:()=>rows.length>1?{error:{code:'23505'}}:{data:rows[0]},
    insert(row){(table==='evenements'?rows:prix).push(row);return this}
  })};
  const run=new Function('env','sb','fetch',wix+';return importerDemandes')(()=>true,sb,
    async()=>({ok:true,json:()=>({submissions:[submission,submission]})}));
  const events=await run();
  assert.equal(events.length,1);
  assert.equal(prix.length,1);
  return {...events[0],prix:prix[0].prix};
}
test('Idol Party, Zoey, remise hiver et réimport Wix',async()=>{
  const e=await importer({option_souhaitee_a9ff:'Personnage supplémentaire',
    personnage_supplementaire_souhaite_xyz:'K-pop · Zoey'});
  assert.equal(e.prix,225);
  assert.equal(e.options.personnages_client,'Rumi');
  assert.equal(app.supplement(e).nom,'Zoey');
  assert.equal(app.optTotal(e.options),45);
  assert.equal(e.prix-app.optTotal(e.options),180);
});
test('Sans supplément, sans nom et cumul couronne',async()=>{
  assert.equal((await importer({})).prix,180);
  const e=await importer({option_souhaitee_a9ff:'Couronne, Personnage supplémentaire'});
  assert.equal(e.prix,235);
  assert.equal(app.supplement(e).nom,'');
});
test('Catalogue et montants identiques côté Wix et formulaire',()=>{
  const extra=new Function('env',wix+';return supplementWix')(()=>true);
  for(const [theme,montant] of Object.entries({Flash:40,Magic:65,Fantastic:80,Célébration:90,'Rising Star':40,'Idol Party':45})){
    const o=extra({option_souhaitee_a9ff:'Personnage supplémentaire'},theme);
    assert.equal(o.cle,app.cleSupplement(theme));
    assert.equal(app.optTotal({[o.cle]:1}),montant);
    assert.equal(o.montant,montant);
  }
});
test('Ancienne fiche, personnage principal distinct et montant conservé',()=>{
  const e={prix:215.65,options:{personnages_client:'Zoey'},notes:'Option : Personnage supplémentaire'};
  assert.deepEqual(app.supplement(e),{nom:'',cle:undefined});
  assert.equal(app.optTotal(e.options),0);
  assert.equal(e.prix,215.65);
});
test('Interprète hors accompagnement, bonus et déplacements',()=>{
  assert.equal(app.remunerationRole('Zoey',[{nom:'A',role:'acc'},{nom:'B',role:'Rumi'}],
    [{prenom:'A',prestation:15},{prenom:'B',prestation:42,bonus_personnel:5,bonus_points:12,deplacement:10}]),25);
});
test('Double clic et devis accepté, le total ne change qu’une fois',()=>{
  const prix={value:180,dispatchEvent(){}};
  const bouton={dataset:{opt:'perso_1h',d:'1'}};
  const run=new Function('$','Event','supplement','cleSupplement','supplementVerrouille',`
    let devisAccepteId=null,optSel={}; const clic=e=>$('optList').fn(e);
    const renderOptions=()=>{}, isResp=()=>true,toast=()=>{};
    ${section(html,'const OPTIONS_FEE =','function renderPrixDetail')}
    ${section(html,'function optionBloquee','function noteOption')}
    ${section(html,'$("optList").addEventListener("click"', '$("horsZoneToggle").addEventListener')}
    clic({target:$("bouton")});clic({target:$("bouton")});
    return optSel;
  `);
  const el=id=>({prix,theme:{value:'Idol Party'},titre:{value:''},bouton:{closest:()=>bouton},
    optList:{addEventListener(_,fn){this.fn=fn}},optionsClientAlert:{querySelector:()=>null}})[id];
  const list=el('optList');
  const execute=locked=>run(id=>id==='optList'?list:el(id),Event,app.supplement,app.cleSupplement,locked);
  assert.deepEqual(execute(true),{});
  assert.equal(prix.value,180);
  assert.deepEqual(execute(false),{perso_1h:1});
  assert.equal(prix.value,225);
});
test('De Wix à la proposition puis à l’attribution de Zoey sans doubler la paie',async()=>{
  const ev=await importer({option_souhaitee_a9ff:'Personnage supplémentaire',
    personnage_supplementaire_souhaite_xyz:'K-pop · Zoey'});
  Object.assign(ev,{type_evenement:'animation',animateurs:'A (acc), B (Rumi)',
    paies:[{prenom:'A',prestation:15},{prenom:'B',prestation:25,deplacement:12}]});
  const run=new Function('ev',`
    const normName=x=>x.toLowerCase(),r2=Number,ROLES_EVT=[];
    ${section(html,'const parseTeam =','let picked = []')}
    ${section(html,'function cleSupplement','function badgesOptionsClient')}
    const fields={},el=k=>fields[k]??={},draft=null;
    ${section(html,'const extra=supplement(ev);','if(draft){')}
    const picked=parseTeam(ev.animateurs),optSel=ev.options;
    const paieMap=new Map(ev.paies.map(p=>[normName(p.prenom),p]));
    const $=el,document={},members=[{prenom:'C'}],isResp=()=>true,isGest=isResp;
    const Option=function(label,value){this.value=value};
    Object.assign($("extraMembre"),{replaceChildren(){this.items=[]},add(o){this.items.push(o.value)}});
    $("type_evenement").value=ev.type_evenement;
    const renderPicked=()=>renderExtra();
    ${section(html,'const syncAnim =','function renderChips')}
    $("animateurs").dispatchEvent=()=>{};
    ${section(html,'function renderExtra()','function renderPicked()')}
    renderExtra();
    const select=$("extraMembre");
    select.value=select.items[0];
    select.onchange();
    select.onchange();
    return [el("role-offre").value,el("prix-offre").value,$("animateurs").value,
      select.disabled,paieMap.size,paieMap.get("c"),ev.prix];
  `);
  assert.deepEqual(run(ev),['Zoey',25,'A (acc), B (Rumi), C (Zoey)',true,3,
    {prenom:'C',prestation:25,deplacement:0},225]);
});
const badges=new Function(`
  const estClient=()=>true, normName=x=>x.toLowerCase(), ROLES_EVT=[];
  const esc=String,tatouagesDemandes=e=>!!e.options?.tatouage;
  ${section(html,'const parseTeam =','let picked = []')}
  ${section(html,'function cleSupplement','function card(e, showDate)')}
  ${section(html,'function personnagesNonAttribues','document.addEventListener')}
  return {badgesOptionsClient,personnagesNonAttribues,optionsFormule};
`)();
const choixWix={option_souhaitee_a9ff:'Personnage supplémentaire',
  un_petit_mot_sur_votre_enfant_prenom_age_tt3x8b:'Elle aime chanter.\r\n➕ Personnage supplémentaire souhaité : Zoey'};
test('Petit mot Wix réel, supplément unique et alerte résolue par le bon rôle',async()=>{
  const e=await importer(choixWix);
  assert.equal(e.prix,225);
  assert.equal(app.optTotal(e.options),45);
  assert.equal(e.options.personnage_supplementaire,'Zoey');
  assert.match(e.notes,/Elle aime chanter/);
  assert.equal(e.notes.match(/Personnage supplémentaire souhaité/g).length,1);
  assert.match(badges.badgesOptionsClient(e),/2e personnage : Zoey/);
  assert.match(badges.badgesOptionsClient({...e,animateurs:'A (Rumi), B (Mira)'}),/interprète à attribuer/);
  assert.doesNotMatch(badges.badgesOptionsClient({...e,animateurs:'A (Rumi), B (Zoey)'}),/interprète à attribuer/);
  const old={notes:'Personnage supplémentaire souhaité : À préciser\n'+choixWix.un_petit_mot_sur_votre_enfant_prenom_age_tt3x8b};
  assert.equal(app.supplement(old).nom,'Zoey');
});
test('Idol Party ancienne sans nom : alerte orange et prix conservé',()=>{
  const e={theme:'Idol Party',prix:215.65,notes:'Option : Personnage supplémentaire',options:{personnages_client:'Zoey'},animateurs:'A (Acc), B (Zoey)'};
  const texte=badges.badgesOptionsClient(e);
  assert.match(texte,/➕ 2e personnage/);assert.match(texte,/ffedd5.*à préciser avec le client/);
  assert.equal(e.prix,215.65);
});
test('Superstar inclut trois rôles sans option même si Wix envoie Zoey',async()=>{
  const theme='Superstar Experience (K-pop) · 2 h';
  const e=await importer({...choixWix,formule_l88xfq:theme+' · 355 €',date_souhaitee_6yyz11:'2027-05-03'});
  assert.equal(e.prix,355);assert.equal(app.optTotal(e.options),0);
  assert.doesNotMatch(e.notes,/personnage supplémentaire/i);
  const saved={theme,prix:350,notes:'Option : Personnage supplémentaire\nPersonnage supplémentaire souhaité : À préciser',
    options:{personnages_client:'Rumi',perso_1h:1,couronne:1,tatouage:1,mascotte:1}};
  const texte=badges.badgesOptionsClient(saved);
  assert.match(texte,/Rumi, Mira et Zoey.*Couronne.*Mascotte surprise.*Tatouages/);
  assert.doesNotMatch(texte,/préciser|Deuxième interprète/);
  assert.equal(badges.optionsFormule(saved).perso_1h,undefined);
  assert.equal(saved.prix,350);assert.equal(saved.options.perso_1h,1);
  assert.deepEqual(badges.personnagesNonAttribues(saved),['Rumi','Mira','Zoey']);
  assert.deepEqual(badges.personnagesNonAttribues({...saved,animateurs:'A (Rumi), B (Mira)'}),['Zoey']);
});
test('Après devis, la proposition par mail ne change pas le solde', async()=>{
  const ev={id:"a",deplacement_client:35.65,theme:"Idol Party",solde:150,prix:215.65,acompte:65.65,acompte_paye:true};
  const calls=[];
  const run=new Function("events","sb","cleSupplement","supplement",`
    const kmCalc={client:45.16},prompt=(q,v)=>v||"Rumi", editingId="a", isResp=()=>true, estSuperstar=()=>false, confirm=()=>true;
    const toast=()=>{},renderExtra=()=>{},renderOptions=()=>{},euro=String,r2=x=>Math.round(x*100)/100;
    const totalSolde=e=>e.solde+(e.supplement||0), OPTIONS_TOUTES={perso_1h:["","",45]};
    const $=k=>({value:events[0][k]});
    ${section(html,'let devisAccepteId=', 'let supplementVerrouille=')}
    devisAccepteId=editingId;return modifierExtraDevis;
  `)([ev],{rpc:async(_,p)=>{
    assert.equal(p.p_trajet,9.51);calls.push(p.p_action);
    return {data:{ev:"a",id:"x",personnage:p.p_nom,montant:p.p_montant+p.p_trajet,trajet:p.p_trajet,etat:p.p_action==="annuler"?"annule":"attente"}};
  },functions:{invoke:async(_,p)=>{calls.push(p.body.type);return {data:{ok:true}}}}},app.cleSupplement,app.supplement);
  await run("perso_1h",false);await run("perso_1h",false);
  await run("perso_1h",true);
  assert.deepEqual(calls,["proposer","AVENANT_PERSO","annuler"]);
  assert.deepEqual([ev.prix,ev.acompte,ev.solde,ev.supplement],[215.65,65.65,150,undefined]);
});
