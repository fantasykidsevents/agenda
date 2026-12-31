const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const html = fs.readFileSync(path.join(__dirname,"..","index.html"),"utf8");
const render = html.slice(html.indexOf("  function renderPolls()"),html.indexOf("  async function refreshPolls()"));
function shown(admin, email, closed=false, votes=null) {
  const elements = {};
  const $ = id => elements[id] ||= {classList:{toggle(){}},innerHTML:"",textContent:""};
  const polls = [{id:"p",titre:"Sondage",dates:[{id:"a",label:"Samedi"},{id:"b",label:"Dimanche"}],destinataires:["a@test.invalid","b@test.invalid","c@test.invalid"],statut:closed?"ferme":"ouvert",date_limite:"2099-01-01T00:00:00Z"}];
  const answers=votes||[{sondage_id:"p",option_id:"a",email:"a@test.invalid",reponse:"oui"},{sondage_id:"p",option_id:"b",email:"b@test.invalid",reponse:"oui"}];
  new Function("isGest","pollEmail","pollRecipients","$","pollCreating","polls","pollAnswers","pollDeadlineFields","pollDeadlineLabel","pollName","pollDateLabel","esc","pollSetMinDeadline",render+"\nrenderPolls();")(
    ()=>admin,()=>email,()=>polls[0].destinataires,$,false,polls,answers,()=>({day:"2099-01-01",time:"00:00"}),()=>"Date",x=>({"a@test.invalid":"Alice", "b@test.invalid":"Bob","c@test.invalid":"Charlie"}[x]||x),x=>x.label,x=>String(x),()=>{});
  return elements.pollList.innerHTML;
}
const a=shown(false,"a@test.invalid");
assert.match(a,/Ta réponse : Samedi/);assert.match(a,/data-poll-save/);
assert.doesNotMatch(a,/Voir les réponses|Bob|Charlie|Sans réponse|Relancer les non-votants|poll-roster/);
const b=shown(false,"b@test.invalid",true);
assert.match(b,/Ta réponse : Dimanche/);assert.doesNotMatch(b,/Alice|Charlie|data-poll-save|poll-roster/);
const c=shown(false,"c@test.invalid");
assert.match(c,/Tu n’as pas encore répondu/);assert.doesNotMatch(c,/Alice|Bob/);
const no=shown(false,"a@test.invalid",false,[{sondage_id:"p",option_id:"__aucune__",email:"a@test.invalid",reponse:"non"}]);
assert.match(no,/Ta réponse : Pas disponible/);
const admin=shown(true,"a@test.invalid");
assert.match(admin,/Voir les réponses \(2\/3\)/);assert.match(admin,/Alice/);assert.match(admin,/Bob/);assert.match(admin,/Charlie/);assert.match(admin,/Relancer les non-votants \(1\)/);
assert.doesNotMatch(html,/Disponibilités issues du sondage :/);
console.log("5 vues des sondages + confidentialité des notes : OK");
