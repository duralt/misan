(function(){
'use strict';
/* tr(): en español devuelve lo mismo; en portada/en y portada/fr, traducir.py cambia el literal por su traducción. */
function tr(s,v){return v?s.replace(/\{(\w+)\}/g,function(_,k){return v[k]}):s}
var IDIOMA=document.documentElement.lang.slice(0,2);
var URL_GUARDAR='/encuesta/api/rest/v1/rpc/encuesta_guardar',
    URL_OTP='/encuesta/api/auth/v1/otp',
    URL_VERIFY='/encuesta/api/auth/v1/verify',
    URL_CORREO='/encuesta/api/rest/v1/rpc/encuesta_dejar_correo',
    URL_ENC='https://misan.do/encuesta/', URL_MISAN='https://misan.do/';
var CLAVE='misan_encuesta_v1', HECHA='misan_encuesta_hecha_v1', PRECIOS=[125,150,199];
var Q=[
{k:'p1',t:tr('¿Organizas sanes, participas, o las dos?'),o:[['organizo',tr('Organizo')],['participo',tr('Participo')],['ambos',tr('Las dos')],['nunca',tr('Nunca he estado en uno')]]},
{k:'p2',t:tr('¿Cuántas personas tiene tu san normalmente?'),o:[['1-5',tr('Hasta 5')],['6-10',tr('De 6 a 10')],['11-15',tr('De 11 a 15')],['16-20',tr('De 16 a 20')],['21+',tr('Más de 20')]]},
{k:'p3',t:tr('¿Cada cuánto se paga?'),o:[['semanal',tr('Cada semana')],['quincenal',tr('Cada quincena')],['mensual',tr('Cada mes')],['otra',tr('De otra forma')]]},
{k:'p4',t:tr('¿De cuánto es la cuota de cada persona?'),o:[['-1000',tr('Menos de RD$1,000')],['1000-2999',tr('De RD$1,000 a RD$2,999')],['3000-5999',tr('De RD$3,000 a RD$5,999')],['6000-9999',tr('De RD$6,000 a RD$9,999')],['10000+',tr('RD$10,000 o más')]]},
{k:'p5',t:tr('¿En qué moneda lo hacen?'),o:[['pesos',tr('En pesos')],['dolares',tr('En dólares')],['ambas',tr('A veces en una, a veces en otra')]]},
{k:'p6',t:tr('¿Cuánto dura el san?'),o:[['-3m',tr('Menos de 3 meses')],['3-6m',tr('De 3 a 6 meses')],['7-12m',tr('De 7 a 12 meses')],['12m+',tr('Más de un año')]]},
{k:'p7',t:tr('¿Cuántos sanes haces al año?'),o:[['1',tr('Uno')],['2',tr('Dos')],['3+',tr('Tres o más')],['seguido',tr('Termina uno y empieza otro')]]},
{k:'p8',t:tr('¿Cómo llevan las cuentas hoy?'),multi:1,o:[['libreta',tr('En una libreta')],['excel',tr('En Excel')],['whatsapp',tr('Por WhatsApp')],['memoria',tr('De memoria')],['app',tr('Con una app')],['otro',tr('De otra forma')]]},
{k:'p9',t:tr('¿Qué te da más dolor de cabeza?'),multi:1,o:[['atrasos',tr('Cobrarle a quien se atrasa')],['fechas',tr('Recordar las fechas')],['cuadre',tr('Que las cuentas cuadren')],['confianza',tr('Que la gente confíe')],['nada',tr('Nada, va bien')]]},
{k:'p10',t:tr('¿La persona que organiza cobra comisión?'),o:[['si',tr('Sí')],['no',tr('No')],['a_veces',tr('A veces')],['no_se',tr('No sé')]]},
{k:'p11',t:'',o:[['si',tr('Sí')],['tal_vez',tr('Tal vez')],['no',tr('No')]]},
{k:'p12',t:tr('¿Qué teléfono usas?'),o:[['iphone',tr('iPhone')],['android',tr('Android')],['otro',tr('Otro')]]}
];
var FILTRO={k:'f1',t:tr('¿Te gustaría organizar un san o entrar en uno?'),o:[['si',tr('Sí')],['tal_vez',tr('Tal vez')],['no',tr('No')]]};
/* Quien nunca ha estado en un san y dice «Sí» o «Tal vez»: mismas claves, preguntas en condicional. */
var NUEVO={
 p2:{t:tr('¿Con cuántas personas harías tu san?')},
 p3:{t:tr('¿Cada cuánto te gustaría pagar?')},
 p4:{t:tr('¿De cuánto podría ser tu cuota?')},
 p5:{t:tr('¿En qué moneda lo harías?'),o:{ambas:tr('En cualquiera de las dos')}},
 p9:{t:tr('¿Qué te preocuparía más de un san?'),o:{atrasos:tr('Que alguien no pague a tiempo'),fechas:tr('Olvidar las fechas'),cuadre:tr('Que las cuentas no cuadren'),confianza:tr('No conocer bien a la gente'),nada:tr('Nada en especial')}}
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
  if(m.indexOf('ENCUESTA_DEMASIADAS')>=0)return tr('Han llegado muchas respuestas desde tu conexión. Intenta de nuevo en un rato.');
  if(m.indexOf('ENCUESTA_LLENA')>=0)return tr('La encuesta ya recibió todas las respuestas que necesitaba. Gracias por querer participar.');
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
  if(n<=6)return tr('Vas bien · {n} de 12',{n:n});
  if(n<=10)return tr('Ya casi · {n} de 12',{n:n});
  return n===11?tr('Faltan 2'):tr('Falta 1');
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
  $titular.textContent=m==='cierre'?(frase||''):tr('¿Cómo es tu san?');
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
    modoHero('cierre',tr('¡Llegaste!'));$ronda.hidden=true;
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
function atras(k){return'<button type="button" class="atras" data-atras>'+tr('Atrás')+'</button>'}
function pantallaInicio(){
  montar('<h1 class="sr">'+tr('¿Cómo es tu san?')+'</h1>'+
  '<div class="premio"><span class="pill">'+tr('Encuesta · 12 preguntas')+'</span><h2>'+tr('Queremos saber cómo se hacen los sanes de verdad.')+'</h2><p>'+tr('MiSan es una app dominicana para llevar las cuentas del san. Con tus respuestas la hacemos a la medida de quienes los organizan.')+'</p></div>'+
  '<div class="acc ini"><button type="button" class="btn" data-empezar>'+tr('Empezar la encuesta')+'</button></div>'+
  '<div class="pie ini"><p class="l"><span>'+tr('Al empezar aceptas que guardemos tus respuestas, sin tu nombre. Tu correo es opcional, al final.')+'</span> <a href="/privacidad/">'+tr('Privacidad')+'</a></p></div>');
  $app.firstChild.classList.add('ini');
  $app.querySelector('[data-empezar]').onclick=function(){if(bloqueo)return;ir('p1')};
}
function pieFinal(){
  return'<div class="pie"><p class="l">'+tr('Guardamos tus respuestas sin tu nombre. Tu correo, solo si lo dejas.')+' <a href="/privacidad/">'+tr('Privacidad')+'</a></p></div>';
}
function etq(k,o){var a=esNunca()&&NUEVO[k]&&NUEVO[k].o;return a&&a[o[0]]?a[o[0]]:o[1]}
function titulo(q){if(esNunca()&&NUEVO[q.k])return NUEVO[q.k].t;return q.k==='p11'?tr('¿Pagarías RD${p} al mes por eso?',{p:S.precio}):q.t}
function pantallaPregunta(q){
  var multi=!!q.multi,k=q.k;
  var sel=multi?(S.r[k]||[]):(k==='f1'?[esNunca()?String(S.r.p1).replace(/^nunca_?/,''):'']:[S.r[k]]);
  var ops=q.o.map(function(o){
    var on=sel.indexOf(o[0])>=0||(k==='p1'&&o[0]==='nunca'&&esNunca());
    return'<button type="button" class="op" aria-pressed="'+on+'" data-c="'+esc(o[0])+'"><span>'+esc(etq(k,o))+'</span><i class="mk" aria-hidden="true"></i></button>';
  }).join('');
  montar(atras()+(k==='p11'?'<p class="antes">'+tr('MiSan manda los recordatorios por WhatsApp y lleva las cuentas del san por ti.')+'</p>':'')+'<h1 id="tit"'+(k==='p11'?' class="tras"':'')+'>'+esc(titulo(q))+'</h1>'+(multi?'<p class="ayuda">'+tr('Puedes marcar varias.')+'</p>':'')+
   '<div class="ops'+(multi?' multi':'')+'" role="group" aria-labelledby="tit">'+ops+'</div>'+
   '<p class="err" role="alert" id="err"></p>'+
   (multi?'<div class="acc"><button type="button" class="btn" data-seguir>'+tr('Seguir')+'</button></div>':'<div class="acc fijo" id="acc"></div>'));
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
    err.textContent=r.red?tr('No hay conexión. Revisa tu internet y vuelve a intentar.'):(r.msg||tr('No pudimos enviar tu respuesta. Intenta otra vez.'));
    acc.innerHTML='<button type="button" class="btn" data-reint>'+tr('Intentar otra vez')+'</button>';
    acc.querySelector('[data-reint]').onclick=function(){terminarNo(q)};
  });
}
function pantallaFinal(){
  montar(atras()+'<h1>'+tr('Listo. ¡Chin a chin, todos llegan!')+'</h1>'+
  '<label class="lbl" for="nota">'+tr('¿Algo que te gustaría que MiSan hiciera?')+' <span class="opc">'+tr('Opcional')+'</span></label>'+
  '<textarea class="campo" id="nota" maxlength="500" rows="3"></textarea><span class="cont" id="cont" aria-hidden="true">0/500</span>'+
  '<div class="tarjeta"><span class="pill">'+tr('Un regalo por tu tiempo')+'</span><h2 style="margin-top:10px">'+tr('70 % de descuento en MiSan Plus')+'</h2><p>'+tr('Con Plus, MiSan manda los recordatorios por WhatsApp y lleva las cuentas por ti. Cuando salga, tus tres primeros meses pagas menos de la tercera parte. Deja tu correo: el descuento queda guardado en tu cuenta.')+'</p>'+
  '<label class="sr" for="correo">'+tr('Tu correo')+'</label>'+
  '<input class="campo" id="correo" type="email" inputmode="email" autocomplete="email" autocapitalize="off" spellcheck="false" placeholder="'+tr('tucorreo@ejemplo.com')+'">'+
  '<p class="sug" id="sug" hidden></p>'+
  '<label class="chk"><input type="checkbox" id="permiso"><span class="cj" aria-hidden="true"></span><span>'+tr('Quiero que MiSan me escriba a este correo.')+'</span></label></div>'+
  '<p class="err" role="alert" id="err"></p>'+
  '<div class="acc fijo"><button type="button" class="btn" id="enviar">'+tr('Enviar')+'</button><button type="button" class="sec" id="sincorreo">'+tr('Enviar sin correo')+'</button></div>'+pieFinal());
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
    var b=document.createElement('button');b.type='button';b.className='enl';b.textContent=tr('¿Quisiste decir {c}?',{c:s});
    b.onclick=function(){correo.value=s;verSugerido();correo.focus()};sug.appendChild(b);sug.hidden=false}
  correo.oninput=verSugerido;verSugerido();
  function terminar(conCorreo){
    if(ocupado)return;
    var mail=correo.value.trim();
    if(conCorreo){
      if(!mail){err.textContent=tr('Escribe tu correo, o toca «Enviar sin correo».');correo.focus();return}
      if(!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(mail)){err.textContent=tr('Ese correo no parece completo. Revisa que tenga el @ y el punto.');correo.focus();return}
    }
    ocupado=true;err.textContent='';
    var b1=document.getElementById('enviar'),b2=document.getElementById('sincorreo');b1.disabled=b2.disabled=true;
    S.nota=nota.value.slice(0,500);
    sync(true).then(function(r){
      if(!r.ok){
        ocupado=false;b1.disabled=b2.disabled=false;
        err.textContent=r.red?tr('No hay conexión. Revisa tu internet y vuelve a tocar «Enviar»; tus respuestas siguen aquí.'):(r.msg||tr('No pudimos enviar tus respuestas. Intenta otra vez.'));
        return;
      }
      if(!conCorreo){borrar(CLAVE);escribir(HECHA,'1');extra.correo='';ir('gracias');return}
      extra.correo=mail;extra.permiso=permiso.checked;
      post(URL_OTP,{email:mail,create_user:true,data:{idioma:IDIOMA}}).then(function(o){
        ocupado=false;b1.disabled=b2.disabled=false;
        if(o.red){err.textContent=tr('No hay conexión para mandar el código. Revisa tu internet y vuelve a intentar.');return}
        if(!o.ok){err.textContent=tr('No pudimos mandar el código a ese correo. Revisa que esté bien escrito o intenta en un momento.');return}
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
  var cajas='';for(var i=1;i<=8;i++)cajas+='<input class="cd" type="text" inputmode="numeric" pattern="[0-9]*" autocomplete="one-time-code" maxlength="8" aria-label="'+tr('Cifra {n}',{n:i})+'">';
  montar(atras()+'<h1>'+tr('Escribe el código de tu correo')+'</h1>'+
  '<p class="ayuda" id="aviso"></p>'+
  '<div class="cods" role="group" aria-label="'+tr('Código del correo')+'">'+cajas+'</div>'+
  '<p class="err" role="alert" id="err"></p>'+
  '<div class="acc fijo"><button type="button" class="btn" id="confirmar" disabled>'+tr('Confirmar')+'</button><button type="button" class="sec" id="otro">'+tr('Mandar otro código')+'</button></div>');
  document.getElementById('aviso').innerHTML=tr('Te mandamos un código a {c}. Vence en una hora.',{c:'<b id="ce" style="font-weight:600;color:var(--tinta);overflow-wrap:anywhere"></b>'});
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
      if(r.red){ocupado=false;conf.disabled=false;err.textContent=tr('No hay conexión. Revisa tu internet y vuelve a tocar «Confirmar».');return}
      var tk=r.ok&&r.json&&r.json.access_token;
      if(!tk){
        ocupado=false;
        err.textContent=tr('Ese código no es. Revisa el último correo que te llegó.');
        inp.forEach(function(x){x.value=''});conf.disabled=true;inp[0].focus();return;
      }
      guardarCorreo(tk);
    });
  }
  function guardarCorreo(tk){
    post(URL_CORREO,{p_id:S.id,p_permiso:!!extra.permiso},{Authorization:'Bearer '+tk}).then(function(r){
      ocupado=false;
      if(r.red){conf.disabled=false;conf.onclick=function(){ocupado=true;conf.disabled=true;err.textContent='';guardarCorreo(tk)};err.textContent=tr('Tu código está bien, pero se cortó la conexión. Toca «Confirmar» para terminar.');return}
      if(!r.ok){conf.disabled=false;conf.onclick=function(){ocupado=true;conf.disabled=true;err.textContent='';guardarCorreo(tk)};err.textContent=msgServidor(r)||tr('Tu código está bien, pero no pudimos guardar tu correo. Toca «Confirmar» para intentar otra vez.');return}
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
    seg=60;otro.disabled=true;otro.textContent=tr('Mandar otro código en {n} s',{n:seg});
    clearInterval(espera);
    espera=setInterval(function(){
      seg--;
      if(seg<=0){clearInterval(espera);otro.disabled=false;otro.textContent=tr('Mandar otro código')}
      else otro.textContent=tr('Mandar otro código en {n} s',{n:seg});
    },1000);
  }
  otro.onclick=function(){
    if(otro.disabled)return;
    err.textContent='';otro.disabled=true;
    post(URL_OTP,{email:extra.correo,create_user:true,data:{idioma:IDIOMA}}).then(function(o){
      if(o.red){otro.disabled=false;err.textContent=tr('No hay conexión. Revisa tu internet y vuelve a intentar.');return}
      if(!o.ok){otro.disabled=false;err.textContent=tr('No pudimos mandar otro código. Espera un momento e intenta de nuevo.');return}
      err.textContent='';cuentaAtras();
    });
  };
  cuentaAtras();
  inp[0].focus();
}
function compartir(btn,msg){
  var datos={title:tr('¿Cómo es tu san? Encuesta de MiSan'),text:tr('Cuéntanos cómo es tu san: 12 preguntas de tocar, menos de 2 minutos.'),url:URL_ENC};
  if(navigator.share){navigator.share(datos).catch(function(){});return}
  var listo=function(){msg.textContent=tr('Enlace copiado. Pégalo donde quieras compartirlo.')};
  var plan=function(){msg.innerHTML=tr('Copia este enlace: {e}',{e:'<b style="font-weight:600;overflow-wrap:anywhere"></b>'});msg.querySelector('b').textContent=URL_ENC};
  try{navigator.clipboard.writeText(URL_ENC).then(listo,plan)}catch(e){plan()}
}
function botonesFinales(){
  return'<div class="acc fijo"><a class="btn" href="'+URL_MISAN+'">'+tr('Conocer MiSan')+'</a><button type="button" class="btn claro" id="comp" style="margin-top:10px">'+tr('Compartir la encuesta')+'</button>'+(PRUEBA?'<button type="button" class="sec" id="otravez">'+tr('Probar otra vez')+'</button>':'')+'<p class="err" role="status" id="msg" style="color:var(--suave);text-align:center"></p></div>';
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
  montar('<h1 class="grande">'+tr('Gracias por tu tiempo.')+'</h1>'+
   '<p class="lead">'+tr('Tus respuestas ya llegaron. Con ellas vamos a hacer que MiSan le sirva mejor a quienes hacen sanes.')+'</p>'+aviso+botonesFinales());
  if(aviso)document.getElementById('aviso2').textContent=tr('Tu descuento quedó guardado con {c}. Entra a MiSan con ese mismo correo.',{c:extra.correo})+(extra.permiso?' '+tr('Te escribiremos cuando salga MiSan Plus.'):'');
  enlazarCompartir();
}
function pantallaAdios(){
  montar('<h1 class="grande">'+tr('Gracias por tu tiempo.')+'</h1>'+
   '<p class="lead">'+tr('Con eso nos basta. Si algún día te animas a hacer un san, MiSan te lleva las cuentas.')+'</p>'+botonesFinales());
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
