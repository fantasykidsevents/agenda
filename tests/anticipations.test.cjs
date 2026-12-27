const {test}=require('node:test');
const assert=require('node:assert/strict');
const read=f=>require('node:fs').readFileSync(require('node:path').join(__dirname,'..',f),'utf8');
const html=read('index.html');
const ouverture=new Function('pad',html.match(/const estSuperstar=.*?;/)[0]+
  html.slice(html.indexOf('function moisAnticipation'),html.indexOf('const jourAnticipation'))+
  'return ouvertureAnticipation;')(n=>String(n).padStart(2,'0'));
test("Dates des demandes en cours",()=>{
  assert.equal(ouverture("2027-05-03",{theme:"Superstar Experience"}),"2027-01-03");
  assert.equal(ouverture("2027-06-05",{theme:"Superstar Experience"}),"2027-02-05");
  assert.equal(ouverture("2027-06-20",{theme:"Flash"}),"2027-03-20");
  assert.equal(ouverture("2027-07-17",{theme:"Flash"}),"2027-04-17");
});
test("Priorité des périodes, mois courts et année bissextile",()=>{
  assert.equal(ouverture("2027-10-23"),"2027-07-23");
  assert.equal(ouverture("2027-10-24"),"2027-05-24");
  assert.equal(ouverture("2027-10-31",{theme:"Superstar Experience"}),"2027-05-31");
  assert.equal(ouverture("2027-12-25"),"2027-06-25");
  assert.equal(ouverture("2027-12-26"),"2027-09-26");
  assert.equal(ouverture("2027-12-31",{titre:"Noël"}),"2027-06-30");
  assert.equal(ouverture("2027-11-02",{theme:"Halloween"}),"2027-06-02");
  assert.equal(ouverture("2028-05-31"),"2028-02-29");
});
test("Un contrat pro ou une fête professionnelle Wix reste immédiat",()=>{
  assert.equal(ouverture("2027-12-25",{type_evenement:"contrat_pro"}),"");
  assert.equal(ouverture("2027-10-30",{notes:"Demande du site\nType : Fête d’entreprise"}),"");
});
test("L’accusé donne la date exacte et précise que la date reste libre",()=>{
  const texte=read('notifier-index.ts').split('\n').find(l=>l.includes("Nous avons bien conservé votre demande"));
  const message=new Function('suivi','premier','dateTexte','personnage',texte+'return texte;')({date_ouverture:"2027-01-03"},"Léa","3 mai","Rumi");
  assert.match(message,/3 janvier 2027/);
  assert.match(message,/pas encore réservée/);
});
