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
    URL_ENC='https://misan.do/fr/encuesta/', URL_MISAN='https://misan.do/fr/';
var CLAVE='misan_encuesta_v1', HECHA='misan_encuesta_hecha_v1', PRECIOS=[125,150,199];
var Q=[
{k:'p1',t:tr('Vous organisez des sans, vous y participez, ou les deux ?'),o:[['organizo',tr('J’organise')],['participo',tr('Je participe')],['ambos',tr('Les deux')],['nunca',tr('Je n’ai jamais fait de san')]]},
{k:'p2',t:tr('Combien de personnes compte votre san, d’habitude ?'),o:[['1-5',tr('Jusqu’à 5')],['6-10',tr('De 6 à 10')],['11-15',tr('De 11 à 15')],['16-20',tr('De 16 à 20')],['21+',tr('Plus de 20')]]},
{k:'p3',t:tr('On paie à quelle fréquence ?'),o:[['semanal',tr('Chaque semaine')],['quincenal',tr('Deux fois par mois')],['mensual',tr('Chaque mois')],['otra',tr('Autrement')]]},
{k:'p4',t:tr('De combien est la cotisation par personne ?'),o:[['-1000',tr('Moins de RD$1,000')],['1000-2999',tr('De RD$1,000 à RD$2,999')],['3000-5999',tr('De RD$3,000 à RD$5,999')],['6000-9999',tr('De RD$6,000 à RD$9,999')],['10000+',tr('RD$10,000 ou plus')]]},
{k:'p5',t:tr('En quelle monnaie ?'),o:[['pesos',tr('En pesos')],['dolares',tr('En dollars')],['ambas',tr('Parfois l’une, parfois l’autre')]]},
{k:'p6',t:tr('Combien de temps dure le san ?'),o:[['-3m',tr('Moins de 3 mois')],['3-6m',tr('De 3 à 6 mois')],['7-12m',tr('De 7 à 12 mois')],['12m+',tr('Plus d’un an')]]},
{k:'p7',t:tr('Combien de sans faites-vous par an ?'),o:[['1',tr('Un')],['2',tr('Deux')],['3+',tr('Trois ou plus')],['seguido',tr('Dès qu’un finit, un autre commence')]]},
{k:'p8',t:tr('Comment tenez-vous les comptes aujourd’hui ?'),multi:1,o:[['libreta',tr('Dans un cahier')],['excel',tr('Sur Excel')],['whatsapp',tr('Par WhatsApp')],['memoria',tr('De mémoire')],['app',tr('Avec une appli')],['otro',tr('Autrement')]]},
{k:'p9',t:tr('Qu’est-ce qui vous donne le plus de mal ?'),multi:1,o:[['atrasos',tr('Relancer les retardataires')],['fechas',tr('Se souvenir des dates')],['cuadre',tr('Que les comptes tombent juste')],['confianza',tr('Que les gens aient confiance')],['nada',tr('Rien, tout va bien')]]},
{k:'p10',t:tr('L’organisateur prend-il une commission ?'),o:[['si',tr('Oui')],['no',tr('Non')],['a_veces',tr('Parfois')],['no_se',tr('Je ne sais pas')]]},
{k:'p11',t:'',o:[['si',tr('Oui')],['tal_vez',tr('Peut-être')],['no',tr('Non')]]},
{k:'p12',t:tr('Quel téléphone utilisez-vous ?'),o:[['iphone',tr('iPhone')],['android',tr('Android')],['otro',tr('Autre')]]}
];
var FILTRO={k:'f1',t:tr('Aimeriez-vous organiser un san ou en rejoindre un ?'),o:[['si',tr('Oui')],['tal_vez',tr('Peut-être')],['no',tr('Non')]]};
/* Quien nunca ha estado en un san y dice «Sí» o «Tal vez»: mismas claves, preguntas en condicional. */
var NUEVO={
 p2:{t:tr('Avec combien de personnes feriez-vous votre san ?')},
 p3:{t:tr('À quelle fréquence aimeriez-vous payer ?')},
 p4:{t:tr('De combien pourrait être votre cotisation ?')},
 p5:{t:tr('En quelle monnaie le feriez-vous ?'),o:{ambas:tr('L’une ou l’autre')}},
 p9:{t:tr('Qu’est-ce qui vous inquiéterait le plus dans un san ?'),o:{atrasos:tr('Que quelqu’un ne paie pas à temps'),fechas:tr('Oublier les dates'),cuadre:tr('Que les comptes ne tombent pas juste'),confianza:tr('Ne pas bien connaître les gens'),nada:tr('Rien de particulier')}}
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
  if(m.indexOf('ENCUESTA_DEMASIADAS')>=0)return tr('Beaucoup de réponses sont arrivées depuis votre connexion. Réessayez dans un moment.');
  if(m.indexOf('ENCUESTA_LLENA')>=0)return tr('Le sondage a déjà reçu toutes les réponses nécessaires. Merci d’avoir voulu participer.');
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
  if(n<=6)return tr('Bien parti · {n} sur 12',{n:n});
  if(n<=10)return tr('Presque fini · {n} sur 12',{n:n});
  return n===11?tr('Encore 2'):tr('Plus qu’une');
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
  $titular.textContent=m==='cierre'?(frase||''):tr('Comment est votre san ?');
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
    modoHero('cierre',tr('Vous y êtes !'));$ronda.hidden=true;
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
function atras(k){return'<button type="button" class="atras" data-atras>'+tr('Retour')+'</button>'}
function pantallaInicio(){
  montar('<h1 class="sr">'+tr('Comment est votre san ?')+'</h1>'+
  '<div class="premio"><span class="pill">'+tr('Sondage · 12 questions')+'</span><h2>'+tr('Nous voulons savoir comment se font vraiment les sans.')+'</h2><p>'+tr('MiSan est une appli dominicaine pour tenir les comptes d’un san (tontine, sol en Haïti). Grâce à vos réponses, nous l’adaptons à celles et ceux qui les organisent.')+'</p></div>'+
  '<div class="acc ini"><button type="button" class="btn" data-empezar>'+tr('Commencer le sondage')+'</button></div>'+
  '<div class="pie ini"><p class="l"><span>'+tr('En commençant, vous acceptez que nous gardions vos réponses, sans votre nom. Votre e-⁠mail est facultatif, à la fin.')+'</span> <a href="/fr/privacidad/">'+tr('Confidentialité')+'</a></p></div>');
  $app.firstChild.classList.add('ini');
  $app.querySelector('[data-empezar]').onclick=function(){if(bloqueo)return;ir('p1')};
}
function pieFinal(){
  return'<div class="pie"><p class="l">'+tr('Nous gardons vos réponses sans votre nom. Votre e-⁠mail, seulement si vous le laissez.')+' <a href="/fr/privacidad/">'+tr('Confidentialité')+'</a></p></div>';
}
function etq(k,o){var a=esNunca()&&NUEVO[k]&&NUEVO[k].o;return a&&a[o[0]]?a[o[0]]:o[1]}
function titulo(q){if(esNunca()&&NUEVO[q.k])return NUEVO[q.k].t;return q.k==='p11'?tr('Paieriez-vous RD${p} par mois pour cela ?',{p:S.precio}):q.t}
function pantallaPregunta(q){
  var multi=!!q.multi,k=q.k;
  var sel=multi?(S.r[k]||[]):(k==='f1'?[esNunca()?String(S.r.p1).replace(/^nunca_?/,''):'']:[S.r[k]]);
  var ops=q.o.map(function(o){
    var on=sel.indexOf(o[0])>=0||(k==='p1'&&o[0]==='nunca'&&esNunca());
    return'<button type="button" class="op" aria-pressed="'+on+'" data-c="'+esc(o[0])+'"><span>'+esc(etq(k,o))+'</span><i class="mk" aria-hidden="true"></i></button>';
  }).join('');
  montar(atras()+(k==='p11'?'<p class="antes">'+tr('MiSan envoie les rappels par WhatsApp et tient les comptes du san à votre place.')+'</p>':'')+'<h1 id="tit"'+(k==='p11'?' class="tras"':'')+'>'+esc(titulo(q))+'</h1>'+(multi?'<p class="ayuda">'+tr('Plusieurs réponses possibles.')+'</p>':'')+
   '<div class="ops'+(multi?' multi':'')+'" role="group" aria-labelledby="tit">'+ops+'</div>'+
   '<p class="err" role="alert" id="err"></p>'+
   (multi?'<div class="acc"><button type="button" class="btn" data-seguir>'+tr('Continuer')+'</button></div>':'<div class="acc fijo" id="acc"></div>'));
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
    err.textContent=r.red?tr('Pas de connexion. Vérifiez Internet et réessayez.'):(r.msg||tr('Nous n’avons pas pu envoyer votre réponse. Réessayez.'));
    acc.innerHTML='<button type="button" class="btn" data-reint>'+tr('Réessayer')+'</button>';
    acc.querySelector('[data-reint]').onclick=function(){terminarNo(q)};
  });
}
function pantallaFinal(){
  montar(atras()+'<h1>'+tr('Terminé. ¡Chin a chin, todos llegan!')+'</h1>'+
  '<label class="lbl" for="nota">'+tr('Qu’aimeriez-vous que MiSan fasse ?')+' <span class="opc">'+tr('Facultatif')+'</span></label>'+
  '<textarea class="campo" id="nota" maxlength="500" rows="3"></textarea><span class="cont" id="cont" aria-hidden="true">0/500</span>'+
  '<div class="tarjeta"><span class="pill">'+tr('Un cadeau pour votre temps')+'</span><h2 style="margin-top:10px">'+tr('70 % de réduction sur MiSan Plus')+'</h2><p>'+tr('Avec Plus, MiSan envoie les rappels par WhatsApp et tient les comptes à votre place. À sa sortie, vous payez moins d’un tiers du prix pendant vos trois premiers mois. Laissez votre e-⁠mail : la réduction reste enregistrée dans votre compte.')+'</p>'+
  '<label class="sr" for="correo">'+tr('Votre e-⁠mail')+'</label>'+
  '<input class="campo" id="correo" type="email" inputmode="email" autocomplete="email" autocapitalize="off" spellcheck="false" placeholder="'+tr('vous@exemple.com')+'">'+
  '<p class="sug" id="sug" hidden></p>'+
  '<label class="chk"><input type="checkbox" id="permiso"><span class="cj" aria-hidden="true"></span><span>'+tr('Je veux que MiSan m’écrive à cette adresse.')+'</span></label></div>'+
  '<p class="err" role="alert" id="err"></p>'+
  '<div class="acc fijo"><button type="button" class="btn" id="enviar">'+tr('Envoyer')+'</button><button type="button" class="sec" id="sincorreo">'+tr('Envoyer sans e-⁠mail')+'</button></div>'+pieFinal());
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
    var b=document.createElement('button');b.type='button';b.className='enl';b.textContent=tr('Vouliez-vous dire {c} ?',{c:s});
    b.onclick=function(){correo.value=s;verSugerido();correo.focus()};sug.appendChild(b);sug.hidden=false}
  correo.oninput=verSugerido;verSugerido();
  function terminar(conCorreo){
    if(ocupado)return;
    var mail=correo.value.trim();
    if(conCorreo){
      if(!mail){err.textContent=tr('Saisissez votre e-⁠mail ou touchez « Envoyer sans e-⁠mail ».');correo.focus();return}
      if(!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(mail)){err.textContent=tr('Cet e-⁠mail semble incomplet. Vérifiez qu’il contient le @ et le point.');correo.focus();return}
    }
    ocupado=true;err.textContent='';
    var b1=document.getElementById('enviar'),b2=document.getElementById('sincorreo');b1.disabled=b2.disabled=true;
    S.nota=nota.value.slice(0,500);
    sync(true).then(function(r){
      if(!r.ok){
        ocupado=false;b1.disabled=b2.disabled=false;
        err.textContent=r.red?tr('Pas de connexion. Vérifiez Internet et touchez de nouveau « Envoyer » ; vos réponses sont toujours là.'):(r.msg||tr('Nous n’avons pas pu envoyer vos réponses. Réessayez.'));
        return;
      }
      if(!conCorreo){borrar(CLAVE);escribir(HECHA,'1');extra.correo='';ir('gracias');return}
      extra.correo=mail;extra.permiso=permiso.checked;
      post(URL_OTP,{email:mail,create_user:true,data:{idioma:IDIOMA}}).then(function(o){
        ocupado=false;b1.disabled=b2.disabled=false;
        if(o.red){err.textContent=tr('Pas de connexion pour envoyer le code. Vérifiez Internet et réessayez.');return}
        if(!o.ok){err.textContent=tr('Nous n’avons pas pu envoyer le code à cet e-⁠mail. Vérifiez l’adresse ou réessayez dans un moment.');return}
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
  var cajas='';for(var i=1;i<=8;i++)cajas+='<input class="cd" type="text" inputmode="numeric" pattern="[0-9]*" autocomplete="one-time-code" maxlength="8" aria-label="'+tr('Chiffre {n}',{n:i})+'">';
  montar(atras()+'<h1>'+tr('Saisissez le code reçu par e-⁠mail')+'</h1>'+
  '<p class="ayuda" id="aviso"></p>'+
  '<div class="cods" role="group" aria-label="'+tr('Code reçu par e-⁠mail')+'">'+cajas+'</div>'+
  '<p class="err" role="alert" id="err"></p>'+
  '<div class="acc fijo"><button type="button" class="btn" id="confirmar" disabled>'+tr('Confirmer')+'</button><button type="button" class="sec" id="otro">'+tr('Envoyer un autre code')+'</button></div>');
  document.getElementById('aviso').innerHTML=tr('Nous avons envoyé un code à {c}. Il expire dans une heure.',{c:'<b id="ce" style="font-weight:600;color:var(--tinta);overflow-wrap:anywhere"></b>'});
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
      if(r.red){ocupado=false;conf.disabled=false;err.textContent=tr('Pas de connexion. Vérifiez Internet et touchez de nouveau « Confirmer ».');return}
      var tk=r.ok&&r.json&&r.json.access_token;
      if(!tk){
        ocupado=false;
        err.textContent=tr('Ce n’est pas le bon code. Vérifiez le dernier e-⁠mail reçu.');
        inp.forEach(function(x){x.value=''});conf.disabled=true;inp[0].focus();return;
      }
      guardarCorreo(tk);
    });
  }
  function guardarCorreo(tk){
    post(URL_CORREO,{p_id:S.id,p_permiso:!!extra.permiso},{Authorization:'Bearer '+tk}).then(function(r){
      ocupado=false;
      if(r.red){conf.disabled=false;conf.onclick=function(){ocupado=true;conf.disabled=true;err.textContent='';guardarCorreo(tk)};err.textContent=tr('Votre code est bon, mais la connexion s’est coupée. Touchez « Confirmer » pour terminer.');return}
      if(!r.ok){conf.disabled=false;conf.onclick=function(){ocupado=true;conf.disabled=true;err.textContent='';guardarCorreo(tk)};err.textContent=msgServidor(r)||tr('Votre code est bon, mais nous n’avons pas pu enregistrer votre e-⁠mail. Touchez « Confirmer » pour réessayer.');return}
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
    seg=60;otro.disabled=true;otro.textContent=tr('Envoyer un autre code dans {n} s',{n:seg});
    clearInterval(espera);
    espera=setInterval(function(){
      seg--;
      if(seg<=0){clearInterval(espera);otro.disabled=false;otro.textContent=tr('Envoyer un autre code')}
      else otro.textContent=tr('Envoyer un autre code dans {n} s',{n:seg});
    },1000);
  }
  otro.onclick=function(){
    if(otro.disabled)return;
    err.textContent='';otro.disabled=true;
    post(URL_OTP,{email:extra.correo,create_user:true,data:{idioma:IDIOMA}}).then(function(o){
      if(o.red){otro.disabled=false;err.textContent=tr('Pas de connexion. Vérifiez Internet et réessayez.');return}
      if(!o.ok){otro.disabled=false;err.textContent=tr('Nous n’avons pas pu envoyer un autre code. Attendez un moment et réessayez.');return}
      err.textContent='';cuentaAtras();
    });
  };
  cuentaAtras();
  inp[0].focus();
}
function compartir(btn,msg){
  var datos={title:tr('Comment est votre san ? Sondage MiSan'),text:tr('Racontez-nous votre san : 12 questions à toucher, moins de 2 minutes.'),url:URL_ENC};
  if(navigator.share){navigator.share(datos).catch(function(){});return}
  var listo=function(){msg.textContent=tr('Lien copié. Collez-le où vous voulez le partager.')};
  var plan=function(){msg.innerHTML=tr('Copiez ce lien : {e}',{e:'<b style="font-weight:600;overflow-wrap:anywhere"></b>'});msg.querySelector('b').textContent=URL_ENC};
  try{navigator.clipboard.writeText(URL_ENC).then(listo,plan)}catch(e){plan()}
}
function botonesFinales(){
  return'<div class="acc fijo"><a class="btn" href="'+URL_MISAN+'">'+tr('Découvrir MiSan')+'</a><button type="button" class="btn claro" id="comp" style="margin-top:10px">'+tr('Partager le sondage')+'</button>'+(PRUEBA?'<button type="button" class="sec" id="otravez">'+tr('Refaire un test')+'</button>':'')+'<p class="err" role="status" id="msg" style="color:var(--suave);text-align:center"></p></div>';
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
  montar('<h1 class="grande">'+tr('Merci pour votre temps.')+'</h1>'+
   '<p class="lead">'+tr('Vos réponses sont arrivées. Elles nous aideront à rendre MiSan plus utile à qui fait des sans.')+'</p>'+aviso+botonesFinales());
  if(aviso)document.getElementById('aviso2').textContent=tr('Votre réduction est enregistrée avec {c}. Connectez-vous à MiSan avec ce même e-⁠mail.',{c:extra.correo})+(extra.permiso?' '+tr('Nous vous écrirons à la sortie de MiSan Plus.'):'');
  enlazarCompartir();
}
function pantallaAdios(){
  montar('<h1 class="grande">'+tr('Merci pour votre temps.')+'</h1>'+
   '<p class="lead">'+tr('C’est tout ce qu’il nous faut. Si un jour un san vous tente, MiSan en tiendra les comptes.')+'</p>'+botonesFinales());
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
