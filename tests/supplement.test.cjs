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
    let optSel={}; const clic=e=>$('optList').fn(e);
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
