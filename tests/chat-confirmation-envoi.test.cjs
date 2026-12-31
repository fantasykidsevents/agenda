const assert = require("node:assert/strict");
const fs=require("node:fs"),path=require("node:path");
const html=fs.readFileSync(path.join(__dirname,"..","index.html"),"utf8");
const extract=(a,b)=>html.slice(html.indexOf(a),html.indexOf(b,html.indexOf(a)));
const handler=extract('  $("chatForm").addEventListener("submit", async (e) => {','  $("msgs").addEventListener("click", async (e) => {');
function setup({fail=false,soundFail=false,renderFail=false,delay=false}={}) {
  let callback, calls=0, rendered=0, release, sent, alerts=[];
  const elems={chatTxt:{value:"Une réponse",style:{}},chatSend:{disabled:false,getBoundingClientRect:()=>({left:0,top:0,width:1})},sortMenu:{classList:{add(){}}},chatForm:{addEventListener(_,fn){callback=fn}}};
  const msgs=[];
  const args={$:id=>elems[id],chatPhoto:null,chatVocal:null,chatCanal:"ev:closed",evOfCanal:()=>({id:"closed",statut:"annule"}),chatStore:{send:async m=>{calls++;sent=m;if(delay)await new Promise(r=>release=r);if(fail)throw Error("Réseau");return m}},chatId:()=>"test-id",chatMe:()=>"Alice",currentUser:{email:"alice@test.invalid"},chatReplyId:"original-id",chatMsgs:msgs,majChatReply:()=>{},clearPhoto:()=>{},clearVocal:()=>{},renderMsgs:()=>{if(renderFail)throw Error("Affichage");rendered++},marquerLu:()=>{},son:()=>{if(soundFail)throw TypeError("The provided value is non-finite")},magicBurst:()=>{},navigator:{onLine:true},toast:m=>alerts.push(m),majSend:()=>{},view:"chat",renderChatList:()=>{},chatBadges:()=>{},chatReload:async()=>{},console:{debug(){},warn(){}}};
  new Function(...Object.keys(args),"let chatEnvoi=false;"+handler)(...Object.values(args));
  return {submit:()=>callback({preventDefault(){}}),calls:()=>calls,rendered:()=>rendered,sent:()=>sent,alerts,msgs,elems,release:()=>release()};
}
async function main(){
  const success=setup({soundFail:true});await success.submit();
  assert.equal(success.msgs.length,1);assert.equal(success.elems.chatTxt.value,"");assert.equal(success.rendered(),1);assert.deepEqual(success.alerts,[]);
  assert.equal(success.sent().evenement_id,"closed");assert.equal(success.sent().reponse_a,"original-id");
  const failed=setup({fail:true});await failed.submit();assert.equal(failed.msgs.length,0);assert.equal(failed.elems.chatTxt.value,"Une réponse");assert.match(failed.alerts[0],/^Pas envoyé/);
  const display=setup({renderFail:true});await display.submit();assert.equal(display.msgs.length,1);assert.match(display.alerts[0],/^Message envoyé/);
  const double=setup({delay:true});const first=double.submit();await double.submit();assert.equal(double.calls(),1);double.release();await first;assert.equal(double.msgs.length,1);
  let notes=0;
  const sound=extract("  function son(type)","  // message du service worker");
  const run=new Function("sonsOn","audio","themeActif","SONS_THEME","SONS","note","console",sound+"\nson('pop');");
  run(()=>true,()=>({currentTime:NaN}),null,{}, {pop:[[880,0,.1]]},()=>notes++,{debug(){}});assert.equal(notes,0);
  run(()=>true,()=>({currentTime:1}),null,{}, {pop:[[880,0,.1]]},()=>{throw TypeError("The provided value is non-finite")},{debug(){}});
  console.log("Message enregistré + son défaillant, échec réel, affichage, double envoi et horloge audio : OK");
}
module.exports=main();
