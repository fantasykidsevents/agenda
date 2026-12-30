const fs=require('node:fs');const path=require('node:path');const {test}=require('node:test');const assert=require('node:assert/strict');
test('aperçu de badges, droits et relances ciblées',async()=>{
const s=fs.readFileSync(path.join(__dirname,'..','notifier-index.ts'),'utf8');
const i=s.indexOf('const BADGES_EV ='),j=s.indexOf('Deno.serve(async (req)',i);assert.ok(i>=0&&j>i);
const result=await new Function("assert", "return (async()=>{"+`
const MAILING_EMAIL=/^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$/;
const MAILING_UUID=/^[0-9a-f-]{36}$/i;
const aujourdhuiBelgique=()=>"2026-12-30";
const json=(x,code=200)=>({x,code});
const responsableDepuisRequete=async req=>req.ok;
const esc=x=>String(x);
const ids=Array.from({length:6},(_,i)=>'10000000-0000-4000-8000-00000000000'+i);
const ev={id:"5a2ec0c3-6910-5b09-8515-1b96afe8cd64",date:"2027-02-14",statut:"confirme"};
const reservations=ids.map((id,i)=>({id,nom:"Famille "+i,email:"famille"+i+"@example.invalid",enfants:2,places:3,acompte_recu:23,confirmee_le:"2026-12-15",invitation:false,annulations:[]}));
reservations[2].acompte_recu=0;reservations[3].invitation=true;reservations[4].annulations=[{n:3}];
const enfants=[{reservation_id:ids[1]},{reservation_id:ids[5]},{reservation_id:ids[5]}];
let sent=[],claims=[],opened=0,updates=[];
const sb={from(table){const q={select(){return q},eq(){return q},or(){return q},limit(){return q},update(v){updates.push(v);return q},maybeSingle(){return Promise.resolve({data:table==="evenements"?ev:{reservation_id:ids[0]},error:null})},then(resolve){resolve({data:table==="reservations"?reservations:enfants,error:null})}};return q;},rpc:async(name,p)=>{if(name==="enfants_ouvrir_campagne"){opened++;return{data:true}};if(name==="enfants_creer_lien")return{data:"a".repeat(64)};claims.push(p.p_res);const r=reservations.find(x=>x.id===p.p_res);return{data:{j:"a".repeat(64),t:"2026-12-30T00:00:00Z",email:r.email,nom:r.nom}}}};
const envoyerEmail=async(...args)=>{sent.push(args)};
`+s.slice(i,j)+`
const p={evenementId:ev.id,type:"BADGES_APERCU"};
const denied=await badgesRequete({ok:false},p);assert.equal(denied.code,403);assert.equal(sent.length,0);
const preview=await badgesRequete({ok:true},p);assert.deepEqual(preview.x.liste,[{id:ids[0],nom:"Famille 0",manque:2},{id:ids[1],nom:"Famille 1",manque:1}]);assert.equal(sent.length,0);assert.equal(claims.length,0);
const send=await badgesRequete({ok:true},{...p,type:"BADGES_RELANCE",ids:[...ids]});assert.equal(send.x.envoyes,2);assert.deepEqual(claims,[ids[0],ids[1]]);assert.equal(sent.length,2);assert.ok(sent.every(a=>a[3].includes(BADGES_PAGE)));assert.ok(updates.every(u=>u.manuelle_le));
sent=[];const group=await badgesRequete({ok:true},{...p,type:"BADGES_GROUPE"});assert.equal(group.x.envoyes,1);assert.equal(opened,1);assert.equal(sent.length,1);
sent=[];const other=await badgesRequete({ok:true},{...p,type:"BADGES_RELANCE",evenementId:"other",ids:[ids[0]]});assert.equal(other.code,400);assert.equal(sent.length,0);
const re=await badgesRequete({ok:true},{...p,type:"BADGES_RENVOYER",reservationId:ids[2]});assert.equal(re.x.envoyes,0);assert.equal(sent.length,0);
assert.equal(await badgesLienAcompte(reservations[2],ev),"");assert.ok((await badgesLienAcompte(reservations[0],ev)).startsWith(BADGES_PAGE));
return true;})()`).call(null,assert);
assert.equal(result,true);
});