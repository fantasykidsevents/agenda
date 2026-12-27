const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const html=fs.readFileSync(process.env.FK_HTML || require('node:path').join(__dirname,'..','index.html'),'utf8');
function section(first,last){
 const a=html.indexOf(first),b=html.indexOf(last,a);
 assert.ok(a>=0&&b>a,first);
 return html.slice(a,b);
}
test('Syntaxe des scripts embarqués',()=>{
 for(const [,js] of html.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script>/gi))new Function(js);
});
test('Les deux périodes gardent les mêmes outils et la recherche ignore les accents',()=>{
 const afficher=new Function('periode','term',`
 const box={querySelectorAll:()=>[]},$=id=>id==='evtsBody'?box:{value:term,querySelectorAll:()=>[]};
 const isGest=()=>true,painsAcces=()=>false,todayISO=()=>"2026-12-19",estHors=()=>false,estNM=()=>false,esc=String,fmtLong=String,placesDispo=()=>null,placesResume=()=>"",isResp=()=>true,peutConfirmerRemise=()=>true;
 ${section('const normaliserOutil=', 'let groupesAvantRecherche')}
 const events=[{id:'a',titre:'Bal de Noël',date:periode==='passes'?'2026-12-13':'2027-01-03',type_evenement:'evenement'}];
 let evtsPeriode=periode;
 ${section('function afficherEvts()', '$("evtsOnglets").addEventListener')}
 afficherEvts();return box.innerHTML;`);
 for(const p of ['passes','avenir']){
  const actions=[...afficher(p,'noel').matchAll(/data-qt="(.*?)"/g)].map(x=>x[1]).sort();
  assert.deepEqual(actions,['achat','bilan','borne','caisse','courses','der','dup','fiche','livre','montage','paiekm','prep','resa','retours','tourn']);
 }
 assert.match(afficher('passes','13/12/2026'),/Bal de Noël/);
 assert.doesNotMatch(afficher('passes','recherche inconnue'),/data-qt/);
});
test('La recherche d’un membre exclut les autres affectations et les comptes',()=>{
 const rechercher=new Function('admin',`
 let isResp=()=>admin,isGest=isResp,estHors=()=>false,jeVoisEv=()=>true,chatMe=()=>"test",anims=e=>[e.animateurs],normName=String,normaliserOutil=x=>String(x).toLowerCase(),view="mine",todayISO=()=>"2026-12-19",esc=String,fmtLong=String,STATUTS={},peutConfirmerRemise=isResp,estNM=()=>false,fkAlias={},zone={replaceChildren(){this.innerHTML=""}},$=id=>id==="fkMatches"?zone:{querySelectorAll:()=>[],value:"bal"},events=["test","autre"].map((a,i)=>({id:i,titre:"Bal",animateurs:a,date:"2026-12-13",type_evenement:"evenement"}));
 ${section('function fkMissionsVisibles','$("fkRecherche").addEventListener')}
 fkRechercheRapide();return zone.innerHTML`);
 assert.match(rechercher(false),/data-fk-ouvrir="0"/);
 assert.doesNotMatch(rechercher(false),/data-fk-ouvrir="1"|data-fk-compte/);
 assert.match(rechercher(true),/data-fk-compte/);
});
test('Export en centimes, tombola, annulation et bonus déjà intégrés',()=>{
 const ventiler=new Function('estVenteTombola',section('function fkVentilerCompte','async function fkExportEvenements')+';return fkVentilerCompte')(v=>v.lignes.every(l=>l.cat==='tombola'));
 const ventes=[['cash',40,'bar'],['cash',20,'tombola'],['sumup',15,'tombola'],['cash',100,'bar',true]].map(([mode,total,cat,annulee])=>({mode,total,lignes:[{cat}],annulee}));
 const result=ventiler({},[{acompte_recu:100,paye_jour:50}],ventes,[{montant:25.04}],[{prestation:67,deplacement:6,bonus_points:12,bonus_personnel:30}]);
 assert.deepEqual(result,[10000,5000,4000,0,2000,1500,0,22500,2504,600,2500,3000,1200,12696]);
});
test('Mon paiement détaille les bonus une seule fois',()=>{
 const afficher=new Function(`
 let mesPaies=[{date:"2026-12-13",titre:"Test",prestation:67,bonus_points:12,bonus_personnel:30,nb_points:5,deplacement:6}],fkMesPaiesErreur=false,gY=2026,gM=11;
 const box={},$=()=>box,myMember=()=>({prenom:"A"}),pad=String,esc=String,parseISO=x=>new Date(x),euro=x=>x+"€",r2=Number;
 ${section("function totPaie(p)", "function bars(")}
 ${section('function lignesGains(prenom)','$("myCostBtn").onclick = openCost;')}
 renderMesGains();return box.innerHTML`);
 for(const montant of ['25€','12€','30€','73€'])assert.ok(afficher().includes(montant));
});
