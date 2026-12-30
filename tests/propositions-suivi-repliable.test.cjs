const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname,"../index.html"),"utf8");
const code = source.slice(source.indexOf("  function blocSuiviOffres("),source.indexOf("  function changementsProposition("));
async function run(){
 const cible={innerHTML:"",current:null,querySelector(){if(this.current!==null)return {open:this.current};const m=this.innerHTML.match(/<details class="fold" data-suivi-propositions( open)?>/);return m?{open:!!m[1]}:null;}};
 let data={chef:true,files:[{ev:"ev1"},{ev:"ev2"}]}, fail=false;
 const mock=()=>fail?Promise.reject(new Error("network")):Promise.resolve(data);
 const suivi=new Function("$","offreRPC","lignesOffresFiche","esc","offreNom","peutConfirmerRemise", "let offreFormSeq=1,editingId='ev1',DEMO=false,apercuMembre=false;"+code+";return suiviOffresFiche;")(()=>cible,mock,files=>"<p>"+files.length+" lignes</p>",String,String,()=>true);
 await suivi({id:"ev1"},1);
 assert.match(cible.innerHTML, /data-suivi-propositions>/);assert.match(cible.innerHTML, /Propositions de rôles \(1\)/);assert.match(cible.innerHTML,/data-relire/);
 cible.current=true;await suivi({id:"ev1"},1);assert.match(cible.innerHTML,/data-suivi-propositions open>/);
 cible.current=false;await suivi({id:"ev1"},1);assert.match(cible.innerHTML,/data-suivi-propositions>/);
 data.brouillon={ordre:["Anne"],role:"Bar"};await suivi({id:"ev1"},1);assert.match(cible.innerHTML,/Brouillon/);assert.match(cible.innerHTML,/data-reprendre-offre/);
 cible.current=null;cible.innerHTML="";await suivi({id:"ev1"},1,true);assert.match(cible.innerHTML,/data-suivi-propositions open>/);
 fail=true;await suivi({id:"ev1"},1);assert.match(cible.innerHTML,/Réessayer/);
 console.log("6 scénarios du suivi repliable OK");
}
run().catch(e=>{console.error(e);process.exitCode=1;});
