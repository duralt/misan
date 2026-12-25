/* Generado por portada/traducir.py desde el archivo en español: no se edita a mano. */
(function(){
'use strict';
/* tr(): en español devuelve lo mismo; en portada/en y portada/fr, traducir.py cambia el literal por su traducción. */
function tr(s,v){return v?s.replace(/\{(\w+)\}/g,function(_,k){return v[k]}):s}
var IDIOMA=document.documentElement.lang.slice(0,2);
var URL_GUARDAR='/encuesta/api/rest/v1/rpc/encuesta_guardar',
    URL_OTP='/encuesta/api/auth/v1/otp',
    URL_VERIFY='/encuesta/api/auth/v1/verify',
    URL_CORREO='/encuesta/api/rest/v1/rpc/encuesta_dejar_correo',
    URL_ENC='https://misan.do/en/encuesta/', URL_MISAN='https://misan.do/en/';
var CLAVE='misan_encuesta_v1', HECHA='misan_encuesta_hecha_v1', PRECIOS=[125,150,199];
var Q=[
{k:'p1',t:tr('Do you organize sans, take part in them, or both?'),o:[['organizo',tr('I organize')],['participo',tr('I take part')],['ambos',tr('Both')],['nunca',tr('I’ve never been in one')]]},
{k:'p2',t:tr('How many people are usually in your san?'),o:[['1-5',tr('Up to 5')],['6-10',tr('6 to 10')],['11-15',tr('11 to 15')],['16-20',tr('16 to 20')],['21+',tr('More than 20')]]},
{k:'p3',t:tr('How often do people pay?'),o:[['semanal',tr('Every week')],['quincenal',tr('Twice a month')],['mensual',tr('Every month')],['otra',tr('Another way')]]},
{k:'p4',t:tr('How much is each person’s contribution?'),o:[['-1000',tr('Less than RD$1,000')],['1000-2999',tr('RD$1,000 to RD$2,999')],['3000-5999',tr('RD$3,000 to RD$5,999')],['6000-9999',tr('RD$6,000 to RD$9,999')],['10000+',tr('RD$10,000 or more')]]},
{k:'p5',t:tr('What currency do you use?'),o:[['pesos',tr('In pesos')],['dolares',tr('In dollars')],['ambas',tr('Sometimes one, sometimes the other')]]},
{k:'p6',t:tr('How long does the san last?'),o:[['-3m',tr('Less than 3 months')],['3-6m',tr('3 to 6 months')],['7-12m',tr('7 to 12 months')],['12m+',tr('More than a year')]]},
{k:'p7',t:tr('How many sans do you do a year?'),o:[['1',tr('One')],['2',tr('Two')],['3+',tr('Three or more')],['seguido',tr('When one ends, another starts')]]},
{k:'p8',t:tr('How do you keep track today?'),multi:1,o:[['libreta',tr('In a notebook')],['excel',tr('In Excel')],['whatsapp',tr('On WhatsApp')],['memoria',tr('From memory')],['app',tr('With an app')],['otro',tr('Another way')]]},
{k:'p9',t:tr('What gives you the biggest headache?'),multi:1,o:[['atrasos',tr('Getting money from people who are late')],['fechas',tr('Remembering the dates')],['cuadre',tr('Making the numbers add up')],['confianza',tr('Getting people to trust it')],['nada',tr('Nothing, it’s going well')]]},
{k:'p10',t:tr('Does the organizer charge a commission?'),o:[['si',tr('Yes')],['no',tr('No')],['a_veces',tr('Sometimes')],['no_se',tr('I don’t know')]]},
{k:'p11',t:'',o:[['si',tr('Yes')],['tal_vez',tr('Maybe')],['no',tr('No')]]},
{k:'p12',t:tr('What phone do you use?'),o:[['iphone',tr('iPhone')],['android',tr('Android')],['otro',tr('Other')]]}
];
var FILTRO={k:'f1',t:tr('Would you like to organize a san or join one?'),o:[['si',tr('Yes')],['tal_vez',tr('Maybe')],['no',tr('No')]]};
/* Quien nunca ha estado en un san y dice «Sí» o «Tal vez»: mismas claves, preguntas en condicional. */
var NUEVO={
 p2:{t:tr('How many people would you do your san with?')},
 p3:{t:tr('How often would you like to pay?')},
 p4:{t:tr('How much could your contribution be?')},
 p5:{t:tr('What currency would you use?'),o:{ambas:tr('Either one')}},
 p9:{t:tr('What would worry you most about a san?'),o:{atrasos:tr('Someone not paying on time'),fechas:tr('Forgetting the dates'),cuadre:tr('The numbers not adding up'),confianza:tr('Not knowing the people well'),nada:tr('Nothing in particular')}}
};
var RUTA_NUEVO=['f1','p2','p3','p4','p5','p9','p11','p12'];
var PASOS=['inicio','f1','final','gracias','adios'].concat(Q.map(function(q){return q.k}));
var $hero=document.getElementById('hero'),$cab=document.getElementById('cab'),$anillo=document.getElementById('anillo'),$titular=document.getElementById('titular'),$srp=document.getElementById('srp');
var $app=document.getElementById('app'), $frase=document.getElementById('frase'), $ronda=document.getElementById('ronda');
var S={id:null,r:{},precio:null,paso:'inicio',nota:''};
var extra={correo:'',permiso:false,token:null}; // nada de esto se guarda
var memoria={};
var PRUEBA=false; // ?o=prueba: el dueño puede repetir el flujo cuantas veces quiera
var bloqueo=false; // candado de transición: ~300 ms tras cambiar de pantalla se ignoran los toques
function ls(){try{return window.localStorage}catch(e){return null}}
function leer(c){try{var l=ls();return l?l.getItem(c):memoria[c]||null}catch(e){return memoria[c]||null}}
function escribir(c,v){try{var l=ls();if(l)l.setItem(c,v);else memoria[c]=v}catch(e){memoria[c]=v}}
function borrar(c){try{var l=ls();if(l)l.removeItem(c)}catch(e){}delete memoria[c]}
function uuid(){
  try{if(crypto.randomUUID)return crypto.randomUUID()}catch(e){}
  var b=new Uint8Array(16);
  try{crypto.getRandomValues(b)}catch(e){for(var i=0;i<16;i++)b[i]=Math.floor(Math.random()*256)}
  b[6]=(b[6]&15)|64;b[8]=(b[8]&63)|128;
  var h=Array.prototype.map.call(b,function(x){return(x+256).toString(16).slice(1)}).join('');
  return h.slice(0,8)+'-'+h.slice(8,12)+'-'+h.slice(12,16)+'-'+h.slice(16,20)+'-'+h.slice(20);
}
function azar3(){
  try{var a=new Uint32Array(1);crypto.getRandomValues(a);return PRECIOS[a[0]%3]}catch(e){return PRECIOS[Math.floor(Math.random()*3)]}
}
function codigoValido(k,c){
  var q=Q.filter(function(x){return x.k===k})[0];if(!q)return false;
  if(k==='p1'&&/^nunca_(si|tal_vez|no)$/.test(c))return true;
  return q.o.some(function(o){return o[0]===c});
}
function limpiarResp(r){
  var out={};
  if(!r||typeof r!=='object')return out;
  Q.forEach(function(q){
    var v=r[q.k];
    if(q.multi){if(Array.isArray(v)){var a=v.filter(function(c){return codigoValido(q.k,c)});if(a.length)out[q.k]=a}}
    else if(typeof v==='string'&&codigoValido(q.k,v))out[q.k]=v;
  });
  return out;
}
function cargar(){
  S.id=uuid();S.precio=azar3();
  try{
    var raw=leer(CLAVE);if(!raw)return;
    var d=JSON.parse(raw);
    if(!d||typeof d.id!=='string'||!/^[0-9a-f-]{20,40}$/i.test(d.id))return;
    S.id=d.id;S.r=limpiarResp(d.r);
    S.precio=PRECIOS.indexOf(d.precio)>=0?d.precio:S.precio;
    S.nota=typeof d.nota==='string'?d.nota.slice(0,500):'';
    S.paso=PASOS.indexOf(d.paso)>=0&&d.paso!=='gracias'&&d.paso!=='adios'?d.paso:'inicio';
  }catch(e){}
}
function persistir(){escribir(CLAVE,JSON.stringify({id:S.id,r:S.r,precio:S.precio,paso:S.paso,nota:S.nota}))}
function origen(){
  try{var o=new URLSearchParams(location.search).get('o');return o&&/^[A-Za-z0-9_-]{1,40}$/.test(o)?o:null}catch(e){return null}
}
/* ---------- red ---------- */
function post(url,body,cab){
  var h={'Content-Type':'application/json','x-misan-app':'encuesta'};if(cab)for(var k in cab)h[k]=cab[k];
  return fetch(url,{method:'POST',headers:h,body:JSON.stringify(body),credentials:'omit'}).then(function(res){
    return res.text().then(function(t){var j=null;try{j=t?JSON.parse(t):null}catch(e){}return{ok:res.ok,status:res.status,json:j}});
  },function(){return{red:true}});
}
function msgServidor(res){
  var m=res&&res.json?(res.json.message||res.json.msg||res.json.error_description||res.json.error||''):'';
  m=typeof m==='string'?m:'';
  if(m.indexOf('ENCUESTA_DEMASIADAS')>=0)return tr('We’ve had a lot of answers from your connection. Try again in a while.');
  if(m.indexOf('ENCUESTA_LLENA')>=0)return tr('The survey already has all the answers it needed. Thank you for wanting to take part.');
  return '';
}
var cola=Promise.resolve();
function sync(term){
  var cuerpo={p_id:S.id,p_respuestas:JSON.parse(JSON.stringify(S.r)),p_precio:S.precio,p_nota:S.nota.trim()?S.nota.trim().slice(0,500):null,p_terminada:!!term,p_origen:origen()};
  var p=cola.then(function(){return post(URL_GUARDAR,cuerpo)}).then(function(res){
    if(res.red)return{ok:false,red:true};
    if(res.ok)return{ok:true};
    return{ok:false,msg:msgServidor(res)};
  });
  cola=p.catch(function(){});
  return p;
}
/* ---------- navegación ---------- */
function num(k){return parseInt(k.slice(1),10)}
function esNunca(){return/^nunca/.test(S.r.p1||'')}
function siguiente(k){
  if(k==='inicio')return'p1';
  if(k==='p1')return S.r.p1==='nunca'?'f1':'p2';
  if(esNunca()){var i=RUTA_NUEVO.indexOf(k);if(i>=0&&i<RUTA_NUEVO.length-1)return RUTA_NUEVO[i+1]}
  if(k==='p12')return'final';
  return'p'+(num(k)+1);
}
function anterior(k){
  if(k==='p1')return'inicio';
  if(k==='f1')return'p1';
  if(esNunca()){var j=RUTA_NUEVO.indexOf(k);if(j>0)return RUTA_NUEVO[j-1]}
  if(k==='final')return'p12';
  return'p'+(num(k)-1);
}
function frase(n){
  if(n<=6)return tr('Going well · {n} of 12',{n:n});
  if(n<=10)return tr('Almost there · {n} of 12',{n:n});
  return n===11?tr('2 to go'):tr('1 to go');
}
function pintarRonda(llenos,act){
  if(!$ronda.firstChild){
    var s='';
    for(var i=0;i<12;i++){s+='<i class="pt"></i>';if(i<11)s+='<i class="ry"></i>'}
    $ronda.innerHTML=s;
  }
  var pts=$ronda.querySelectorAll('.pt'),rs=$ronda.querySelectorAll('.ry');
  for(var i=0;i<12;i++){
    var antes=pts[i].classList.contains('on');
    pts[i].className='pt'+(i<llenos?' on':(i===act?' act':''));
    if(i<llenos&&!antes&&rondaPintada)pts[i].classList.add('pop');
    if(i<11)rs[i].className='ry'+(i<llenos?' on':'');
  }
  rondaPintada=true;
}
var rondaPintada=false;
function armaAnillo(){
  if($anillo.firstChild)return;
  var h='';
  for(var i=0;i<12;i++){
    var a=(-90+30*i)*Math.PI/180,t=i===0?19:15,x=60+44*Math.cos(a)-t/2,y=60+44*Math.sin(a)-t/2;
    h+='<rect class="pu'+(i===0?' tu':'')+'" style="--i:'+i+'" x="'+x.toFixed(1)+'" y="'+y.toFixed(1)+'" width="'+t+'" height="'+t+'" rx="4"/>';
  }
  $anillo.innerHTML=h;
}
function modoHero(m,frase){ // m: 'entrada' | 'cierre' | null (cabecera clara)
  $hero.hidden=!m;$cab.hidden=!!m;
  if(!m)return;
  armaAnillo();
  $hero.className='hero'+(m==='cierre'?' cierre'+(frase?'':' sin-titular'):' ini');
  if(m==='entrada')$titular.setAttribute('aria-hidden','true');else $titular.removeAttribute('aria-hidden');
  $titular.textContent=m==='cierre'?(frase||''):tr('What’s your san like?');
  var c=$anillo.cloneNode(true);$anillo.parentNode.replaceChild(c,$anillo);$anillo=c; // reinicia la animación
}
function cabecera(k){
  var q=k==='f1'?1:(k.charAt(0)==='p'&&!isNaN(num(k))?num(k):0);
  if(k==='inicio'){
    modoHero('entrada');$ronda.hidden=true;
    rondaPintada=false;pintarRonda(0,0);
  }else if(q){
    modoHero(null);$ronda.hidden=false;
    var n=q;
    pintarRonda(n-1,n-1);
    $frase.textContent=frase(n);
    $ronda.setAttribute('aria-valuenow',n);
    $ronda.setAttribute('aria-valuetext',frase(n));
  }else if(k==='final'){
    modoHero('cierre',tr('You made it!'));$ronda.hidden=true;
  }else{modoHero('cierre','');$ronda.hidden=true}
}
function esc(t){return String(t).replace(/[&<>"]/g,function(c){return{'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]})}
function ir(k){
  bloqueo=true;setTimeout(function(){bloqueo=false},300);
  S.paso=k;
  if(k!=='gracias'&&k!=='adios')persistir();
  cabecera(k);
  pintar(k);
  window.scrollTo(0,0);
}
function montar(html){
  $app.innerHTML='<div class="pan entra">'+html+'</div>';
  var h=$app.querySelector('h1');
  if(h){h.setAttribute('tabindex','-1');try{h.focus({preventScroll:true})}catch(e){}}
}
function pintar(k){
  if(k==='inicio')return pantallaInicio();
  if(k==='final')return pantallaFinal();
  if(k==='gracias')return pantallaGracias();
  if(k==='adios')return pantallaAdios();
  if(k==='f1')return pantallaPregunta(FILTRO);
  var q=Q.filter(function(x){return x.k===k})[0];
  pantallaPregunta(q);
}
function atras(k){return'<button type="button" class="atras" data-atras>'+tr('Back')+'</button>'}
function pantallaInicio(){
  montar('<h1 class="sr">'+tr('What’s your san like?')+'</h1>'+
  '<div class="premio"><span class="pill">'+tr('Survey · 12 questions')+'</span><h2>'+tr('We want to know how sans really work.')+'</h2><p>'+tr('MiSan is a Dominican app for keeping track of a san (rotating savings group). With your answers, we shape it around the people who organize them.')+'</p></div>'+
  '<div class="acc ini"><button type="button" class="btn" data-empezar>'+tr('Start the survey')+'</button></div>'+
  '<div class="pie ini"><p class="l"><span>'+tr('By starting, you agree that we save your answers, without your name. Your email is optional, at the end.')+'</span> <a href="/en/privacidad/">'+tr('Privacy')+'</a></p></div>');
  $app.firstChild.classList.add('ini');
  $app.querySelector('[data-empezar]').onclick=function(){if(bloqueo)return;ir('p1')};
}
function pieFinal(){
  return'<div class="pie"><p class="l">'+tr('We save your answers without your name. Your email, only if you leave it.')+' <a href="/en/privacidad/">'+tr('Privacy')+'</a></p></div>';
}
function etq(k,o){var a=esNunca()&&NUEVO[k]&&NUEVO[k].o;return a&&a[o[0]]?a[o[0]]:o[1]}
function titulo(q){if(esNunca()&&NUEVO[q.k])return NUEVO[q.k].t;return q.k==='p11'?tr('Would you pay RD${p} a month for that?',{p:S.precio}):q.t}
function pantallaPregunta(q){
  var multi=!!q.multi,k=q.k;
  var sel=multi?(S.r[k]||[]):(k==='f1'?[esNunca()?String(S.r.p1).replace(/^nunca_?/,''):'']:[S.r[k]]);
  var ops=q.o.map(function(o){
    var on=sel.indexOf(o[0])>=0||(k==='p1'&&o[0]==='nunca'&&esNunca());
    return'<button type="button" class="op" aria-pressed="'+on+'" data-c="'+esc(o[0])+'"><span>'+esc(etq(k,o))+'</span><i class="mk" aria-hidden="true"></i></button>';
  }).join('');
  montar(atras()+(k==='p11'?'<p class="antes">'+tr('MiSan sends the reminders on WhatsApp and keeps track of the san for you.')+'</p>':'')+'<h1 id="tit"'+(k==='p11'?' class="tras"':'')+'>'+esc(titulo(q))+'</h1>'+(multi?'<p class="ayuda">'+tr('You can choose more than one.')+'</p>':'')+
   '<div class="ops'+(multi?' multi':'')+'" role="group" aria-labelledby="tit">'+ops+'</div>'+
   '<p class="err" role="alert" id="err"></p>'+
   (multi?'<div class="acc"><button type="button" class="btn" data-seguir>'+tr('Continue')+'</button></div>':'<div class="acc fijo" id="acc"></div>'));
  var ba=$app.querySelector('[data-atras]');
  if(ba)ba.onclick=function(){if(bloqueo)return;ir(anterior(k))};
  var botones=[].slice.call($app.querySelectorAll('.op'));
  var temporizador=null;
  if(multi){
    var seg=$app.querySelector('[data-seguir]');
    var actual=function(){return botones.filter(function(b){return b.getAttribute('aria-pressed')==='true'}).map(function(b){return b.getAttribute('data-c')})};
    seg.disabled=!actual().length;
    botones.forEach(function(b){b.onclick=function(){
      if(bloqueo)return;
      var c=b.getAttribute('data-c'),on=b.getAttribute('aria-pressed')!=='true';
      if(k==='p9'){
        if(c==='nada'&&on)botones.forEach(function(x){x.setAttribute('aria-pressed',x===b?'true':'false')});
        else{b.setAttribute('aria-pressed',on);if(on)botones.forEach(function(x){if(x.getAttribute('data-c')==='nada')x.setAttribute('aria-pressed','false')})}
      }else b.setAttribute('aria-pressed',on);
      seg.disabled=!actual().length;
    }});
    seg.onclick=function(){
      if(bloqueo)return;var a=actual();if(!a.length)return;
      S.r[k]=a;persistir();sync(false);ir(siguiente(k));
    };
  }else{
    botones.forEach(function(b){b.onclick=function(){
      if(bloqueo)return;
      var c=b.getAttribute('data-c');
      if(temporizador&&(k==='f1'?S.r.p1==='nunca_'+c:S.r[k]===c))return; // mismo toque repetido: no se manda dos veces
      botones.forEach(function(x){x.setAttribute('aria-pressed',x===b?'true':'false')});
      if(k==='p1'){
        var viejo=S.r.p1?(esNunca()?'n':'o'):null,nuevo=c==='nunca'?'n':'o';
        if(viejo&&viejo!==nuevo){for(var i=2;i<=12;i++)delete S.r['p'+i]}
      }
      if(k==='f1'){S.r.p1='nunca_'+c}else{S.r[k]=c}
      persistir();
      var esNo=(k==='f1'&&c==='no');
      if(!esNo)sync(false);
      clearTimeout(temporizador);
      temporizador=setTimeout(function(){
        if(esNo)return terminarNo(q);
        ir(siguiente(k));
      },250);
    }});
  }
}
function terminarNo(q){
  var err=document.getElementById('err'),acc=document.getElementById('acc');
  err.textContent='';acc.innerHTML='';
  sync(true).then(function(r){
    if(r.ok){borrar(CLAVE);escribir(HECHA,'no');ir('adios');return}
    err.textContent=r.red?tr('No connection. Check your internet and try again.'):(r.msg||tr('We couldn’t send your answer. Try again.'));
    acc.innerHTML='<button type="button" class="btn" data-reint>'+tr('Try again')+'</button>';
    acc.querySelector('[data-reint]').onclick=function(){terminarNo(q)};
  });
}
function pantallaFinal(){
  montar(atras()+'<h1>'+tr('Done. ¡Chin a chin, todos llegan!')+'</h1>'+
  '<label class="lbl" for="nota">'+tr('Anything you’d like MiSan to do?')+' <span class="opc">'+tr('Optional')+'</span></label>'+
  '<textarea class="campo" id="nota" maxlength="500" rows="3"></textarea><span class="cont" id="cont" aria-hidden="true">0/500</span>'+
  '<div class="tarjeta"><span class="pill">'+tr('A gift for your time')+'</span><h2 style="margin-top:10px">'+tr('70% off MiSan Plus')+'</h2><p>'+tr('With Plus, MiSan sends the reminders on WhatsApp and keeps track for you. When it comes out, for your first three months you pay less than a third of the price. Leave your email: the discount is saved to your account.')+'</p>'+
  '<label class="sr" for="correo">'+tr('Your email')+'</label>'+
  '<input class="campo" id="correo" type="email" inputmode="email" autocomplete="email" autocapitalize="off" spellcheck="false" placeholder="'+tr('you@example.com')+'">'+
  '<p class="sug" id="sug" hidden></p>'+
  '<label class="chk"><input type="checkbox" id="permiso"><span class="cj" aria-hidden="true"></span><span>'+tr('I want MiSan to write to me at this email.')+'</span></label></div>'+
  '<p class="err" role="alert" id="err"></p>'+
  '<div class="acc fijo"><button type="button" class="btn" id="enviar">'+tr('Send')+'</button><button type="button" class="sec" id="sincorreo">'+tr('Send without email')+'</button></div>'+pieFinal());
  var nota=document.getElementById('nota'),cont=document.getElementById('cont'),err=document.getElementById('err'),
      correo=document.getElementById('correo'),permiso=document.getElementById('permiso');
  nota.value=S.nota;correo.value=extra.correo;permiso.checked=extra.permiso;
  var cuenta=function(){cont.textContent=nota.value.length+'/500'};cuenta();
  nota.oninput=function(){S.nota=nota.value.slice(0,500);cuenta();persistir()};
  $app.querySelector('[data-atras]').onclick=function(){if(bloqueo)return;ir('p12')};
  var ocupado=false;
  // «¿Quisiste decir …@gmail.com?»: solo sugiere; se corrige al tocarlo.
  var sug=document.getElementById('sug');
  function sugerido(m){
    var i=m.lastIndexOf('@');if(i<1||/\s/.test(m))return null;
    var d=m.slice(i+1).toLowerCase(),bien=['gmail.com','hotmail.com','outlook.com','yahoo.com','icloud.com','live.com','msn.com','hotmail.es','outlook.es','yahoo.es','me.com','mail.com','email.com','aol.com','ymail.com','gmx.com','proton.me','protonmail.com'];
    if(d.length<5||d.indexOf('.')<0||/\.$/.test(d)||bien.indexOf(d)>=0)return null;
    function dist(a,b){var t=[],x,y;for(x=0;x<=a.length;x++){t[x]=[x]}for(y=0;y<=b.length;y++){t[0][y]=y}
      for(x=1;x<=a.length;x++)for(y=1;y<=b.length;y++){var c=a.charAt(x-1)===b.charAt(y-1)?0:1,v=Math.min(t[x-1][y]+1,t[x][y-1]+1,t[x-1][y-1]+c);
        if(x>1&&y>1&&a.charAt(x-1)===b.charAt(y-2)&&a.charAt(x-2)===b.charAt(y-1))v=Math.min(v,t[x-2][y-2]+1);t[x][y]=v}
      return t[a.length][b.length]}
    var mejor=null,menor=99;
    for(var k=0;k<7;k++){var q=dist(d,bien[k]),tope=bien[k].length>=9?2:1;if(q<=tope&&q<menor){menor=q;mejor=bien[k]}}
    return mejor?m.slice(0,i)+'@'+mejor:null}
  function verSugerido(){
    var s=sugerido(correo.value.trim());sug.textContent='';
    if(!s){sug.hidden=true;return}
    var b=document.createElement('button');b.type='button';b.className='enl';b.textContent=tr('Did you mean {c}?',{c:s});
    b.onclick=function(){correo.value=s;verSugerido();correo.focus()};sug.appendChild(b);sug.hidden=false}
  correo.oninput=verSugerido;verSugerido();
  function terminar(conCorreo){
    if(ocupado)return;
    var mail=correo.value.trim();
    if(conCorreo){
      if(!mail){err.textContent=tr('Enter your email, or tap “Send without email”.');correo.focus();return}
      if(!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(mail)){err.textContent=tr('That email doesn’t look complete. Check that it has the @ and the dot.');correo.focus();return}
    }
    ocupado=true;err.textContent='';
    var b1=document.getElementById('enviar'),b2=document.getElementById('sincorreo');b1.disabled=b2.disabled=true;
    S.nota=nota.value.slice(0,500);
    sync(true).then(function(r){
      if(!r.ok){
        ocupado=false;b1.disabled=b2.disabled=false;
        err.textContent=r.red?tr('No connection. Check your internet and tap “Send” again; your answers are still here.'):(r.msg||tr('We couldn’t send your answers. Try again.'));
        return;
      }
      if(!conCorreo){borrar(CLAVE);escribir(HECHA,'1');extra.correo='';ir('gracias');return}
      extra.correo=mail;extra.permiso=permiso.checked;
      post(URL_OTP,{email:mail,create_user:true,data:{idioma:IDIOMA}}).then(function(o){
        ocupado=false;b1.disabled=b2.disabled=false;
        if(o.red){err.textContent=tr('No connection to send the code. Check your internet and try again.');return}
        if(!o.ok){err.textContent=tr('We couldn’t send the code to that email. Check that it’s spelled right or try again in a moment.');return}
        pantallaCodigo(true);
      });
    });
  }
  document.getElementById('enviar').onclick=function(){terminar(true)};
  document.getElementById('sincorreo').onclick=function(){terminar(false)};
}
var espera=null;
function pantallaCodigo(){
  cabecera('final');
  var cajas='';for(var i=1;i<=8;i++)cajas+='<input class="cd" type="text" inputmode="numeric" pattern="[0-9]*" autocomplete="one-time-code" maxlength="8" aria-label="'+tr('Digit {n}',{n:i})+'">';
  montar(atras()+'<h1>'+tr('Enter the code from your email')+'</h1>'+
  '<p class="ayuda" id="aviso"></p>'+
  '<div class="cods" role="group" aria-label="'+tr('Code from your email')+'">'+cajas+'</div>'+
  '<p class="err" role="alert" id="err"></p>'+
  '<div class="acc fijo"><button type="button" class="btn" id="confirmar" disabled>'+tr('Confirm')+'</button><button type="button" class="sec" id="otro">'+tr('Send another code')+'</button></div>');
  document.getElementById('aviso').innerHTML=tr('We sent a code to {c}. It expires in one hour.',{c:'<b id="ce" style="font-weight:600;color:var(--tinta);overflow-wrap:anywhere"></b>'});
  document.getElementById('ce').textContent=extra.correo;
  var inp=[].slice.call($app.querySelectorAll('.cd')),err=document.getElementById('err'),conf=document.getElementById('confirmar'),otro=document.getElementById('otro');
  var ocupado=false;
  function valor(){return inp.map(function(x){return x.value}).join('')}
  function largoValido(n){return n===6||n===8}
  function reparte(txt,desde){
    var d=txt.replace(/\D/g,''),entero=largoValido(d.length);
    if(entero){desde=0;inp.forEach(function(x){x.value=''})}
    d=d.slice(0,8-desde);
    for(var i=0;i<d.length;i++)inp[desde+i].value=d.charAt(i);
    var sig=Math.min(desde+d.length,7);inp[sig].focus();
    err.textContent='';
    revisar(entero);
  }
  /* El código es de 6 u 8 cifras: se envía solo al llegar a 8 o al pegarlo entero; con 6 escritas, con «Confirmar». */
  function revisar(entero){
    var v=valor();conf.disabled=!largoValido(v.length);
    if(v.length===8||(entero&&largoValido(v.length)))verificar();
  }
  inp.forEach(function(x,i){
    x.oninput=function(){
      var t=x.value.replace(/\D/g,'');
      if(t.length>1){x.value='';reparte(t,i);return}
      x.value=t;err.textContent='';
      if(t&&i<7)inp[i+1].focus();
      revisar();
    };
    x.onkeydown=function(e){
      if(e.key==='Backspace'&&!x.value&&i>0){inp[i-1].focus();inp[i-1].value=''}
      else if(e.key==='ArrowLeft'&&i>0)inp[i-1].focus();
      else if(e.key==='ArrowRight'&&i<7)inp[i+1].focus();
      else if(e.keyCode===13&&!conf.disabled)conf.click();
    };
    x.onpaste=function(e){
      var t=(e.clipboardData||window.clipboardData).getData('text');
      e.preventDefault();reparte(t,i);
    };
    x.onfocus=function(){try{x.select()}catch(e){}};
  });
  function verificar(){
    if(ocupado)return;var v=valor();if(!largoValido(v.length))return;
    ocupado=true;conf.disabled=true;err.textContent='';
    post(URL_VERIFY,{type:'email',email:extra.correo,token:v}).then(function(r){
      if(r.red){ocupado=false;conf.disabled=false;err.textContent=tr('No connection. Check your internet and tap “Confirm” again.');return}
      var tk=r.ok&&r.json&&r.json.access_token;
      if(!tk){
        ocupado=false;
        err.textContent=tr('That’s not the right code. Check the latest email you received.');
        inp.forEach(function(x){x.value=''});conf.disabled=true;inp[0].focus();return;
      }
      guardarCorreo(tk);
    });
  }
  function guardarCorreo(tk){
    post(URL_CORREO,{p_id:S.id,p_permiso:!!extra.permiso},{Authorization:'Bearer '+tk}).then(function(r){
      ocupado=false;
      if(r.red){conf.disabled=false;conf.onclick=function(){ocupado=true;conf.disabled=true;err.textContent='';guardarCorreo(tk)};err.textContent=tr('Your code is right, but the connection dropped. Tap “Confirm” to finish.');return}
      if(!r.ok){conf.disabled=false;conf.onclick=function(){ocupado=true;conf.disabled=true;err.textContent='';guardarCorreo(tk)};err.textContent=msgServidor(r)||tr('Your code is right, but we couldn’t save your email. Tap “Confirm” to try again.');return}
      borrar(CLAVE);escribir(HECHA,'1');
      extra.token=null;
      clearInterval(espera);
      ir('gracias');
    });
  }
  conf.onclick=verificar;
  $app.querySelector('[data-atras]').onclick=function(){if(bloqueo)return;clearInterval(espera);ir('final')};
  var seg=0;
  function cuentaAtras(){
    seg=60;otro.disabled=true;otro.textContent=tr('Send another code in {n} s',{n:seg});
    clearInterval(espera);
    espera=setInterval(function(){
      seg--;
      if(seg<=0){clearInterval(espera);otro.disabled=false;otro.textContent=tr('Send another code')}
      else otro.textContent=tr('Send another code in {n} s',{n:seg});
    },1000);
  }
  otro.onclick=function(){
    if(otro.disabled)return;
    err.textContent='';otro.disabled=true;
    post(URL_OTP,{email:extra.correo,create_user:true,data:{idioma:IDIOMA}}).then(function(o){
      if(o.red){otro.disabled=false;err.textContent=tr('No connection. Check your internet and try again.');return}
      if(!o.ok){otro.disabled=false;err.textContent=tr('We couldn’t send another code. Wait a moment and try again.');return}
      err.textContent='';cuentaAtras();
    });
  };
  cuentaAtras();
  inp[0].focus();
}
function compartir(btn,msg){
  var datos={title:tr('What’s your san like? MiSan survey'),text:tr('Tell us what your san is like: 12 tap-to-answer questions, less than 2 minutes.'),url:URL_ENC};
  if(navigator.share){navigator.share(datos).catch(function(){});return}
  var listo=function(){msg.textContent=tr('Link copied. Paste it wherever you want to share it.')};
  var plan=function(){msg.innerHTML=tr('Copy this link: {e}',{e:'<b style="font-weight:600;overflow-wrap:anywhere"></b>'});msg.querySelector('b').textContent=URL_ENC};
  try{navigator.clipboard.writeText(URL_ENC).then(listo,plan)}catch(e){plan()}
}
function botonesFinales(){
  return'<div class="acc fijo"><a class="btn" href="'+URL_MISAN+'">'+tr('Get to know MiSan')+'</a><button type="button" class="btn claro" id="comp" style="margin-top:10px">'+tr('Share the survey')+'</button>'+(PRUEBA?'<button type="button" class="sec" id="otravez">'+tr('Try again')+'</button>':'')+'<p class="err" role="status" id="msg" style="color:var(--suave);text-align:center"></p></div>';
}
function enlazarCompartir(){
  document.getElementById('comp').onclick=function(){compartir(this,document.getElementById('msg'))};
  var o=document.getElementById('otravez');
  if(o)o.onclick=function(){reiniciar();ir('inicio')};
}
function reiniciar(){ // solo modo prueba: borra todo y empieza con un id nuevo
  borrar(CLAVE);borrar(HECHA);
  S.id=uuid();S.precio=azar3();S.r={};S.nota='';
  extra.correo='';extra.permiso=false;extra.token=null;
}
function pantallaGracias(){
  var ok=leer(HECHA)==='no';if(ok)return pantallaAdios();
  var aviso=extra.correo?'<p class="lead" id="aviso2"></p>':'';
  montar('<h1 class="grande">'+tr('Thank you for your time.')+'</h1>'+
   '<p class="lead">'+tr('Your answers are in. We’ll use them to make MiSan work better for people who do sans.')+'</p>'+aviso+botonesFinales());
  if(aviso)document.getElementById('aviso2').textContent=tr('Your discount is saved under {c}. Sign in to MiSan with that same email.',{c:extra.correo})+(extra.permiso?' '+tr('We’ll write to you when MiSan Plus comes out.'):'');
  enlazarCompartir();
}
function pantallaAdios(){
  montar('<h1 class="grande">'+tr('Thank you for your time.')+'</h1>'+
   '<p class="lead">'+tr('That’s all we need. If you ever decide to do a san, MiSan keeps track of it for you.')+'</p>'+botonesFinales());
  enlazarCompartir();
}
/* ---------- arranque ---------- */
[].forEach.call(document.querySelectorAll('.idi a'),function(a){a.setAttribute('href',a.getAttribute('href')+location.search)}); // ?o=… sigue al cambiar de idioma
PRUEBA=origen()==='prueba';
if(PRUEBA)document.getElementById('cinta').hidden=false;
cargar();
if(PRUEBA&&leer(HECHA)){reiniciar()}
var hecha=leer(HECHA);
if(hecha){cabecera('gracias');hecha==='no'?pantallaAdios():pantallaGracias()}
else{
  if(Object.keys(S.r).length)sync(false);
  ir(S.paso);
}
})();
