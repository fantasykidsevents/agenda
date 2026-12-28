const assert=require("node:assert/strict");
const html=require("node:fs").readFileSync(require("node:path").join(__dirname,"../index.html"),"utf8");
const changes=new Function(html.slice(html.indexOf("function changementsProposition("),html.indexOf("function configOffres("))+"return changementsProposition")();
const fiche={date:"2027-02-21",theme:"Magic · 1 h",heure_debut:"15:00:00",heure_fin:"16:00:00"};
assert.deepEqual(changes(fiche,{...fiche,heure_debut:"15:00",notes:"ok"}),[]);
assert.deepEqual(changes(fiche,{...fiche,theme:"Flash · 30 min"}),["Formule · Magic · 1 h → Flash · 30 min"]);
assert.equal(changes(fiche,{...fiche,heure_debut:"14:57",heure_fin:"15:57"}).length,2);
