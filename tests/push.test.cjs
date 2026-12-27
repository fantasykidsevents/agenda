const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),vm=require('node:vm');
const read=f=>fs.readFileSync(require('node:path').join(__dirname,'..',f),'utf8');
const html=read('index.html');
const code=html.slice(html.indexOf('const pushSupported ='),html.indexOf('// Ouvrir une animation depuis une notification'));
function app(rows=new Map(),local=true){
  const sub={endpoint:'test',toJSON:()=>({endpoint:'test',keys:{auth:'a',p256dh:'p'}})};
  const state={writes:0,creates:0,time:0,rows,messages:[]};
  const reg={pushManager:{getSubscription:async()=>local?sub:null,subscribe:async opts=>{
    assert.equal(opts.userVisibleOnly,true);
    assert.deepEqual([...opts.applicationServerKey],[1,2,3]);
    state.creates++;local=true;return sub;
  }}};
  const nodes={notifBtn:{},testBtn:{}};
  const ctx=vm.createContext({
    atob,Date:{now:()=>state.time},DEMO:false,currentUser:{email:'A@TEST.EXAMPLE'},
    window:{PushManager:{},Notification:{}},Notification:{permission:'granted'},
    CFG:{VAPID_PUBLIC_KEY:'AQID'},navigator:{serviceWorker:{ready:Promise.resolve(reg)}},
    document:{addEventListener:(name,f)=>{if(name==='visibilitychange')state.visible=f}},
    $:id=>nodes[id],myMember:()=>ctx.currentUser,toast:m=>state.messages.push(m),
    sb:{from:t=>({upsert:async(row,opt)=>{
      assert.equal(t,'push_subscriptions');assert.equal(opt.onConflict,'endpoint');state.writes++;
      if(state.fail)return {error:new Error('offline')};
      rows.set(row.endpoint,{...row});return {};
    }}),functions:{invoke:async(name,{body})=>{
      assert.equal(name,'notifier');assert.equal(body.type,'TEST');
      return {data:{pushs:rows.size}};
    }}}
  });
  vm.runInContext(code,ctx);
  return Object.assign(state,{ctx,sync:ctx.synchroniserPush,button:nodes.testBtn.onclick});
}
test('Réouverture après suppression serveur, puis bouton de test',async()=>{
  assert.match(html,/currentUser = user;\s*void synchroniserPush\(\)/);
  const a=app();await a.sync();a.rows.delete('test');
  const b=app(a.rows);await b.sync();
  assert.deepEqual(b.rows.get('test'),{endpoint:'test',auth:'a',p256dh:'p',email:'a@test.example'});
  assert.equal(b.creates,0);assert.deepEqual(b.messages,[]);
  await b.button();assert.match(b.messages[0],/^Test envoyé : 1 notif/);
});
test('Création, appels simultanés, visibilité et réessai après échec',async()=>{
  const a=app(new Map(),false);
  await Promise.all([a.sync(),a.sync()]);assert.equal(a.creates,1);
  a.time=1799999;await a.sync();assert.equal(a.writes,1);
  a.time++;a.ctx.document.visibilityState='hidden';a.visible();await new Promise(setImmediate);
  assert.equal(a.writes,1);
  a.fail=true;a.ctx.document.visibilityState='visible';a.visible();await new Promise(setImmediate);
  assert.equal(a.writes,2);
  a.fail=false;a.visible();await new Promise(setImmediate);assert.equal(a.writes,3);
  assert.deepEqual(a.messages,[]);
});
test('Aucune action sans permission, compte, clé ou support, ni en démo',async()=>{
  for(const patch of [{DEMO:true},{currentUser:null},{CFG:{}},{window:{}},
    {Notification:{permission:'denied'}},{Notification:{permission:'default'}}]){
    const a=app(new Map(),false);Object.assign(a.ctx,patch);await a.sync();
    assert.equal(a.writes+a.creates,0);assert.deepEqual(a.messages,[]);
  }
});
test('Le service worker demande l’affichage du push',async()=>{
  const sw=read('sw.js');let push,promise,title;
  const self={addEventListener:(_,f)=>push=f,clients:{matchAll:async()=>[]},
    registration:{showNotification:async t=>title=t}};
  vm.runInNewContext(sw.slice(sw.indexOf('self.addEventListener("push"'),sw.indexOf('self.addEventListener("notificationclick"')),{self,majPastille:async()=>{}});
  push({data:{json:()=>({title:'Test Fantasy'})},waitUntil:p=>promise=p});
  await promise;assert.equal(title,'Test Fantasy');
});
