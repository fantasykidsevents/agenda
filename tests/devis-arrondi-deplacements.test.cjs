const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const h = fs.readFileSync(path.join(__dirname,"..","index.html"),"utf8");
const extract=(start,end)=>h.slice(h.indexOf(start),h.indexOf(end,h.indexOf(start)));
const setup=new Function(`const normName=s=>(s||"").toLowerCase();const euro=x=>x.toFixed(2)+" €";let devisAccepteId=null,devisDejaEnvoyeId=null,kmAjouteDansPrix=null;const picked=[{nom:"A"},{nom:"B"}];const transportDe=p=>p==="B"?{mode:"train",billet:1.26}:{mode:"voiture"};const paieMap=new Map();
${extract("  function fraisDeplacementInclus(ev)","  let currentUser")}
${extract("  const r2 =","  async function calculerKmAnimation")}
return {arrondirDeplacementClient,arrondirPremierDevis,recalculerMontantsAnimation,paieMap,ancien:()=>{devisDejaEnvoyeId="x";kmAjouteDansPrix=36.76;},accepte:()=>devisAccepteId="x"}`)();
for(const [x,y] of [[36.76,36.8],[36.70,36.7],[36.71,36.8],[0,0],[0.01,.1],[36.99,37],[100.1,100.1],[36.8,36.8],[36.09,36.1]])assert.equal(setup.arrondirDeplacementClient(x),y);
const res={detail:{trajets:[{id:"client",km:130},{id:"domicile:a",prenom:"a",km:12}],conducteur:"A",tarifClient:.25,tarifEquipe:.15}};
setup.recalculerMontantsAnimation(res);
assert.equal(res.client,36.8);
assert.equal(res.detail.clientAvantArrondi,36.76);
assert.equal(res.detail.kmClient,142);
assert.deepEqual(res.detail.equipe.map(m=>m.montant),[21.3,1.26]);
assert.deepEqual([...setup.paieMap.values()].map(m=>m.deplacement),[21.3,1.26]);
setup.ancien();setup.recalculerMontantsAnimation(res);assert.equal(res.client,36.76);
setup.accepte();setup.recalculerMontantsAnimation(res);assert.equal(res.client,36.76);
const ev={type_evenement:"animation",statut:"en_attente",prix:216.76,solde:166.76,acompte:50,deplacement_client:36.76,km_detail:{fraisInclusPrix:true,equipe:[{montant:21.3}]}};
setup.arrondirPremierDevis(ev);assert.equal(ev.prix,216.8);assert.equal(ev.solde,166.8);assert.equal(ev.deplacement_client,36.8);assert.equal(ev.acompte,50);assert.deepEqual(ev.km_detail.equipe,[{montant:21.3}]);setup.arrondirPremierDevis(ev);assert.equal(ev.prix,216.8);
for(const v of [{...ev,deplacement_client:36.76,prix:216.76,statut:"confirme"},{...ev,deplacement_client:36.76,prix:216.76,acompte_paye:true},{...ev,deplacement_client:36.76,prix:216.76,km_detail:{fraisInclusPrix:false}}]){let avant=JSON.stringify(v);setup.arrondirPremierDevis(v);assert.equal(JSON.stringify(v),avant)}
assert.match(h,/if\(devisApres && devisPremierEnvoi\)arrondirPremierDevis\(ev\)/);
console.log("Arrondi client : OK");
