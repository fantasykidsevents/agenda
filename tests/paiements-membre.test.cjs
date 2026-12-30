const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const html=fs.readFileSync(path.join(__dirname,'..','index.html'),'utf8');
const start=html.indexOf('function detailGainMembre(');
const end=html.indexOf('async function ouvrirPaiementMembre(',start);
assert.ok(start>=0&&end>start,'member payment helper');
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const travelStart=html.indexOf('function lignesDetailDeplacement(');
const travelEnd=html.indexOf('function lignesGains(',travelStart);
assert.ok(travelStart>=0&&travelEnd>travelStart);
const detail=new Function('esc','euro','r2',html.slice(travelStart,travelEnd)+html.slice(start,end)+';return detailGainMembre;')(esc,n=>Number(n).toFixed(2)+' €',n=>Math.round(n*100)/100);
const event={type:'evenement',pre:60,dep:8,net:68,perso:15,points:20,nb:5,motif:'Chorégraphies'};
test('montants enregistrés, points, valeur par point et motif personnel',()=>{
 const out=detail(event);
 for(const label of ['Prestation de base : 25.00 €','Points attribués : 5','Valeur d’un point : ≈ 4.00 €','Rémunération des points : 20.00 €','Bonus personnel : 15.00 € · Chorégraphies','Déplacements : 8.00 €'])assert.ok(out.includes(label),label);
 assert.equal(event.net,68);
});
test('zéro point et points non attribués sont distincts',()=>{
 assert.ok(detail({...event,pre:25,net:33,perso:0,points:0,nb:0}).includes('Points attribués : 0'));
 assert.ok(!detail({...event,perso:0,points:0,nb:0}).includes('Valeur d’un point'));
 const out=detail({...event,pre:25,net:33,perso:0,points:0,nb:null});
 assert.ok(out.includes('Points : non attribués'));
 assert.ok(out.includes('Bonus personnel : aucun'));
});
test('une animation ordinaire ne reçoit pas de faux points ni bonus',()=>{
 const out=detail({type:'animation',pre:25,dep:10,net:35,perso:0,points:0,nb:null});
 assert.ok(!out.includes('Points')&&!out.includes('Bonus'));
});
test('motif échappé et arrondi conservé',()=>{
 assert.ok(detail({...event,motif:'<script>alert(1)</script>'}).includes('&lt;script&gt;'));
 assert.ok(detail({...event,motif:''}).includes('motif non renseigné'));
 const out=detail({type:'evenement',pre:44.33,dep:1.04,net:45.35,perso:0,points:19.33,nb:3});
 assert.ok(out.includes('≈ 6.44 €')&&out.includes('Arrondi : -0.02 €'));
});

test('les noms de covoiturage et motifs des exceptions sont échappés',()=>{
 const out=detail({...event,detailDepl:{trajet:{conducteur:true,km:40,passagers:['<b>Nom</b>']},tarif:.15,exceptions:[{mode:'supplement',motif:'<img onerror=alert(1)>',montant:2}]}});
 assert.ok(out.includes('&lt;b&gt;Nom&lt;/b&gt;')&&out.includes('&lt;img onerror=alert(1)&gt;'));
 assert.ok(!out.includes('<img onerror'));
});
