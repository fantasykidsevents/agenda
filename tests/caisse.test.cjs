const assert = require("node:assert/strict");
const html = require("node:fs").readFileSync(require("node:path").join(__dirname,"../index.html"),"utf8");
const extrait = (a,b) => html.slice(html.indexOf(a),html.indexOf(b,html.indexOf(a)));
const calcul = new Function("estHors", [
  extrait("const cpMontant =", "let cpBusy"),
  extrait("function totPaie(", "function bars("),
  extrait("const cleTicket =", "const num = (v)"),
  extrait("function cpFluxLiquide(", "async function cpChargerFlux"),
  "return cpFluxLiquide"
].join("\n"))(e=>e.hors);
const init = {started_at:"2026-11-16T15:55:36Z"};
const events = [{id:1,type_evenement:"evenement",date:"2026-12-13"},{id:2,type_evenement:"animation"}];
const vente = {evenement_id:1,mode:"cash",total:"23.50",created_at:"2026-12-13T10:00Z"};
const resa = {evenement_id:1,mode_paiement:"cash",paye_jour:"962.50",acompte_recu:200};
const paie = {id:1,evenement_id:2,paye:true,paye_le:"2026-12-20",mode_paiement:"liquide",prestation:40,deplacement:5.03,arrondi_5c:true};
const flux = calcul(init,events,
  [vente,{...vente,total:500},{...vente,annulee:true},{...vente,mode:"sumup"},{...vente,evenement_id:2},{...vente,created_at:"2026-11-16T15:00Z"}],
  [resa,{...resa,mode_paiement:"bancontact"},{...resa,paye_jour:0}],
  [paie,{...paie,paye:false},{...paie,paye_le:"2026-11-15"},{...paie,mode_paiement:null},{...paie,mode_paiement:"virement"}]);
assert.deepEqual(flux.map(m=>[m.type,m.montant]),[["entree",523.5],["entree",962.5],["sortie",45]]);
const achat = {id:1,groupe:"a",evenement_id:1,date:"2026-12-13",mode_paiement:"liquide",montant:"12.30"};
const achats = rows => calcul(init,events,[],[],[],rows).map(m=>[m.type,m.montant]);
assert.deepEqual(achats([achat,{...achat,id:2,montant:7.7}]),[["sortie",20]]);
assert.deepEqual(achats([null,"virement","carte","autre"].map(mode_paiement=>({...achat,mode_paiement}))),[]);
assert.deepEqual(achats([{...achat,date:"2026-11-12"}]),[]);
assert.deepEqual(achats([{...achat,montant:9}]),[["sortie",9]]);
assert.deepEqual(achats([]),[]);

require("node:test")("Caisse connectée : recettes, paies et achats restent distincts", async () => {
  const tables = {
    ventes:[{...vente,total:523.50}], reservations:[resa], depenses:[],
    paies:[[40,0],[47.11,0],[30.05,2.38],[36.09,18.76]].map(([prestation,deplacement],id)=>
      ({...paie,id,evenement_id:1,prestation,deplacement}))
  };
  const charger = new Function("DEMO","estHors","lignesStatsFantasy","cpFluxLiquide",
    extrait("async function cpChargerFlux(", "function cpEtat(")+"return cpChargerFlux"
  )(false,e=>e.hors,async table=>tables[table],calcul);
  const lignes = await charger(init,events);
  assert.deepEqual(lignes.map(m=>[m.type,m.montant]),[
    ["entree",523.5],["entree",962.5],["sortie",40],["sortie",47.1],["sortie",32.4],["sortie",54.85]
  ]);
  tables.depenses.push(achat);
  assert.deepEqual((await charger(init,events)).map(m=>m.montant),[523.5,962.5,40,47.1,32.4,54.85,12.3]);
});
