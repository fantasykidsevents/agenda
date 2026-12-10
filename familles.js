function habillage(titre){
 const nom=String(titre||"").normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();
 const theme=/\bnoel\b|christmas/.test(nom)?"noel":/k[\s‐‑–-]*pop/.test(nom)?"kpop":/halloween|frissons/.test(nom)?"halloween":"nuit";
 const root=document.documentElement;
 if(theme==="nuit"&&nom){
  const n=Array.from(nom).reduce((a,c)=>(a*31+c.codePointAt(0))>>>0,0);
  const h=195+n%66;
  for(const [key,sl] of Object.entries({fond:"65% 12%",lueur:"53% 40%",accent:"60% 30%",reflet:"53% 43%",pale:"53% 95%"}))
    root.style.setProperty("--"+key,"hsl("+h+" "+sl+")");
 }else for(const k of ["fond","lueur","accent","reflet","pale"])root.style.removeProperty("--"+k);
 if(root.dataset.theme===theme)return;
 root.dataset.theme=theme;
 const etoile='<path fill="currentColor" d="M0-12Q1-1 9 0Q1 1 0 12Q-1 1-9 0Q-1-1 0-12"/>';
 const orbe='<circle r="14" fill="url(#boule)" stroke="currentColor"/><path d="M-13 0Q0-8 13 0M-13 0Q0 8 13 0M0-14Q-12 0 0 14Q12 0 0-14" stroke="currentColor" fill="none" stroke-width=".8"/><rect x="-3" y="-17" width="6" height="4" fill="currentColor"/>';
 const cristal='<path d="M0-15L10-3L0 15L-10-3Z M0-15L-4-3L0 15L4-3Z M-10-3H10" fill="none" stroke="currentColor"/>';
 const lune='<path d="M5-13A14 14 0 1 0 14 7A14 14 0 0 1 5-13" fill="currentColor"/>';
 const motif=({noel:orbe,kpop:cristal,halloween:lune,nuit:etoile})[theme];
 const bras=[0,1].map(i=>`<g transform="${i?"translate(390) scale(-1 1)":""}">
 <path d="M-4 30Q46 64 125 -3M-4 13Q95 48 143-5" fill="none" stroke="currentColor" stroke-width=".7"/>
 ${[20,55,91].map((x,j)=>{const y=[109,71,38][j]+(i&&j!==2?-9:0);return `<path d="M${x} 0V${y}" stroke="currentColor" stroke-width=".85"/><g transform="translate(${x} ${y}) scale(${[.68,1,.6][j]})">${j===1?motif:etoile}</g>`}).join("")}
 ${[[39,136,4],[82,103,7],[102,121,3],[15,57,3],[30,88,2],[75,46,3],[61,114,2],[115,78,2],[16,166,2],[54,177,6],[28,199,3],[91,145,2],[106,13,3]].map(([x,y,r])=>`<g transform="translate(${x} ${y}) scale(${r/10})">${etoile}</g>`).join("")}</g>`).join("");
 document.querySelector(".decor").innerHTML=`<defs><radialGradient id="boule" cx=".28" cy=".27" r=".75"><stop stop-color="#ffac85"/><stop offset=".45" stop-color="#d02b3c"/><stop offset="1" stop-color="#690620"/></radialGradient></defs>${bras}`;
}
habillage("");
