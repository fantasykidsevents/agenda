const assert=require("node:assert/strict"),fs=require("node:fs"),path=require("node:path");
const h=fs.readFileSync(path.join(__dirname,"..","index.html"),"utf8");
const take=(a,b)=>{const i=h.indexOf(a),j=h.indexOf(b,i);assert.ok(i>=0&&j>i,a);return h.slice(i,j);};
const base=take("  const sansAccents =","  const prixFormule =")+take("  const estPack =","  // ❄️ Mois creux");
const opts=take("  function optionBloquee(k)","  $(\"horsZoneToggle\").addEventListener");
const tat=take("  const tatouagesDemandes =","  // Le solde affiché au parent");
const cost=take("  const optPrixDansTotal =","  function renderPrixDetail");
function fixture(theme,n,resp,confirmOk=true,type="animation"){
  let handler;const nodes={theme:{value:theme},titre:{value:"Anniversaire"},type_evenement:{value:type},prix:{value:"230"},optList:{addEventListener(_,f){handler=f}},optResume:{},optTot:{},horsZoneToggle:{}};
  const ev={id:"e",fiche:{reponses:{nb_enfants:n}}};
  const cat=[["tatouage","Atelier tatouages",2,""],["couronne","Couronne",10,""]];
  const catalogue=Object.fromEntries(cat.map(x=>[x[0],x]));
  const args={ $:id=>nodes[id], events:[ev],editingId:"e",isResp:()=>resp,confirm:()=>confirmOk,toast:()=>{},supplement:()=>null,cleSupplement:()=>null,estSuperstar:()=>false,renderExtra:()=>{},optCatalogue:()=>cat.slice(),OPTIONS_TOUTES:catalogue,esc:String,euro:String,TAT:2,couronnePourAnimation:()=>null,optTexte:()=>"",renderPrixDetail:()=>{},afficherExtraDevis:()=>{},supplementVerrouille:false,devisAccepteId:null};
  const f=new Function(...Object.keys(args),base+tat+cost+";let optSel={};"+opts+";return {renderOptions,optionBloquee,exceptionTatouagesPossible,depassementTatouages,getOptions:()=>({...optSel})};");
  const api=f(...Object.values(args)); api.renderOptions();
  return {api,nodes,click:()=>handler({target:{closest:()=>({dataset:{opt:"tatouage",toggle:"1"}})}})};
}
let a=fixture("Fantastic · 1 h 30",11,true);
assert.match(a.nodes.optList.innerHTML,/\+ Exception/);
a.click();assert.deepEqual(a.api.getOptions(),{tatouage_exception:1,tatouage:1});
assert.match(a.nodes.optList.innerHTML,/Exception autorisée/);
assert.equal(a.nodes.prix.value,"230");
a.click();assert.deepEqual(a.api.getOptions(),{});
a=fixture("Fantastic · 1 h 30",11,true,false);a.click();assert.deepEqual(a.api.getOptions(),{});
a=fixture("Fantastic · 1 h 30",11,false);assert.doesNotMatch(a.nodes.optList.innerHTML,/\+ Exception/);a.click();assert.deepEqual(a.api.getOptions(),{});
a=fixture("Fantastic · 1 h 30",10,true);assert.doesNotMatch(a.nodes.optList.innerHTML,/\+ Exception/);a.click();assert.deepEqual(a.api.getOptions(),{tatouage:1});
for(const f of ["Flash · 30 min","Pack Duo","Célébration · 2 h","Superstar Experience"]){a=fixture(f,25,true);assert.doesNotMatch(a.nodes.optList.innerHTML,/\+ Exception/);a.click();assert.deepEqual(a.api.getOptions(),{});}
a=fixture("Magic · 1 h",6,true);assert.match(a.nodes.optList.innerHTML,/\+ Exception/);a.click();assert.deepEqual(a.api.getOptions(),{tatouage_exception:1,tatouage:1});
a=fixture("Fantastic",11,true,true,"evenement");a.click();assert.deepEqual(a.api.getOptions(),{});
console.log("Exceptions tatouages : affichage, clic, confirmation, droits et prix vérifiés.");
