const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const read=f=>fs.readFileSync(path.join(__dirname,'..',f),'utf8');
const html=read('index.html'), ts=read('notifier-index.ts');
function section(src,a,b){const x=src.indexOf(a),y=src.indexOf(b,x);assert.ok(x>=0&&y>x,a);return src.slice(x,y)}
const helper=section(ts,'async function planificateurDepuisRequete','Deno.serve(async').replace('req: Request): Promise<boolean>','req)');
test('les propositions utilisent les préférences prestations et un échec est retenté',async()=>{
 const jobs=['envoye','desactive','echec','erreur'].map((x,i)=>({id:x,bail:x,email:i+'@example.invalid',tag:'offre-'+i,contenu:'test'}));
 const acks=[],sent=[];
 const sb={rpc:async(n,p)=>n==='fk_reclamer_push_propositions'?{data:jobs}:(acks.push(p),{data:true}),
   from:()=>({select(){return this},eq(k,email){this.email=email;return this},maybeSingle(){return this.email.startsWith('3')?{error:new Error('db')}:{data:{choix:{prestation:{push:!this.email.startsWith('1')},rappels:{push:false}}}}}})};
 const f=new Function('env','fetch','sb','envoyerPush','console',helper+';return livrerPropositions')(()=>'',()=>{},sb,async(e,p,o)=>{sent.push(o);return e.startsWith('0')?1:0},{info(){}});
 const stats=await f();
 assert.equal(stats.prises,4);assert.equal(stats.envoyees,1);assert.equal(stats.desactivees,1);assert.equal(stats.aRetenter,2);
 assert.ok(sent.every(o=>o.categorie==='prestation'&&o.autorisePush));
 assert.deepEqual(acks.map(a=>a.p_resultat),['envoye','desactive','echec','echec']);
});
test('le planificateur exige une preuve service_role',async()=>{
 const f=new Function('env','fetch','sb','envoyerPush','console',helper+';return planificateurDepuisRequete')(
 k=>({SUPABASE_SERVICE_ROLE_KEY:'secret',SUPABASE_ANON_KEY:'public',SUPABASE_URL:'https://example.invalid'}[k]||''),
 async(u,o)=>({ok:o.headers.Authorization==='Bearer valid',json:async()=>true}),{},()=>{},{});
 for(const [token,expected] of [['secret',true],['valid',true],['invalid',false]])assert.equal(await f({headers:{get:()=> 'Bearer '+token}}),expected);
});
test('réactiver renouvelle uniquement cet appareil et conserve son ancien enregistrement si échec',async()=>{
 const code=section(html,'function inscrirePush(email, renouveler','async function synchroniserPush');
 function fixture(fail){
  const log=[],rows=[];let sub={endpoint:'old',unsubscribe:async()=>{log.push('unsubscribe');sub=null;return true},toJSON:()=>({endpoint:'old',keys:{p256dh:'p',auth:'a'}})};
  const reg={pushManager:{getSubscription:async()=>sub,subscribe:async()=>{log.push('subscribe');sub={endpoint:'new',toJSON:()=>({endpoint:'new',keys:{p256dh:'p2',auth:'a2'}})};return sub}}};
  const sb={from:()=>({upsert:async(o)=>(rows.push(o.endpoint),{error:fail?new Error('test'):null}),delete(){log.push('delete');return this},eq(k,v){log.push(k+'='+v);return this}})};
  const f=new Function('navigator','sb','emailPush','CFG','b64ToU8','console','let dernierPush=null,inscriptionPush=null;'+code+';return inscrirePush')(
    {serviceWorker:{ready:Promise.resolve(reg)}},sb,()=> 'a@example.invalid',{VAPID_PUBLIC_KEY:'dummy'},()=>new Uint8Array(),{warn(){}});
  return {f,log,rows};
 }
 const a=fixture(false);await a.f('a@example.invalid');assert.deepEqual(a.log,[]);await a.f('a@example.invalid',true);
 assert.deepEqual(a.rows,['old','new']);assert.deepEqual(a.log,['unsubscribe','subscribe','delete','email=a@example.invalid','endpoint=old']);
 const b=fixture(true);await assert.rejects(b.f('a@example.invalid',true));assert.ok(!b.log.includes('delete'));
});
