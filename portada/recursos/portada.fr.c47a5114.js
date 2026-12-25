/* Generado por portada/traducir.py desde el archivo en español: no se edita a mano. */
(function () {
  'use strict';
  var app = document.getElementById('app');
  /* La plantilla con la que se repinta #app: solo lo que cambia. Lo que va con data-fijo está escrito una sola vez, en la
     página, y aquí es un elemento vacío que el motor no toca. */
  var TPL = /*html*/`
<div class="pagina">
<main>

<!-- a) Inicio: la oferta, fija desde el primer segundo, y la calculadora con la ronda -->
<section id="inicio" class="oscuro hero">
<div class="w">
<header class="cab-sitio" data-fijo="cabecera"></header>
<div class="hero-txt" id="contenido" tabindex="-1" data-fijo="oferta"></div>
<div class="calc claro" id="calcula">
<div class="hoja">
<div class="hoja-cab">
<h2 class="hoja-t" id="lbl-turno">Touchez votre tour</h2>
<p class="hoja-ej">{%resumen%} · <a href="#datos">Modifier</a></p>
</div>
<div class="ronda" role="group" aria-labelledby="lbl-turno" style="--cols-cel: {%colsCel%}; --cols-pc: {%colsPc%}">
<sc-for list="{%turnos%}" as="t">
<button type="button" class="puesto tap {%t.cls%}" onClick="{%t.pick%}" aria-pressed="{%t.pressed%}"><span class="oculto">Tour </span><span class="p-num">{%t.num%}</span><sc-if value="{%t.mio%}"><span class="p-tu">Vous</span></sc-if><span class="oculto">{%t.quien%}</span><span class="p-fecha">{%t.fecha%}</span></button>
</sc-for>
</div>
<p class="antes-que">{%antesTxt%}</p>
<div class="res" aria-live="polite">
<p class="res-l">{%resL%}</p>
<p class="res-fecha">{%fechaCobro%}</p>
<p class="res-llegan">Vous recevez <span class="monto"><span class="rd">RD$</span>{%teLleganN%}</span></p>
<p class="res-nota">{%notaCobro%}</p>
</div>
<div class="accion">
<a href="{%urlNuevo%}" class="boton tap" data-cta>Préparez un san gratuit<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h12M10 4l5 5-5 5"/></svg></a>
<p class="micro">Connexion par e-⁠mail · sans mot de passe · sans carte</p>
</div>
<link data-fijo="hoja">
<link data-fijo="hoja">
<div class="datos" id="datos">
<h3 class="datos-t">Modifiez les données de votre san</h3>
<p class="datos-p">Ceci est un exemple : dans votre san, vous fixez ensemble la cotisation et les dates.</p>
<div class="ctrl ctrl-fila c-num">
<span class="ctrl-l" id="lbl-numeros">Numéros<span class="ctrl-n">Un par date</span></span>
<div class="paso" role="group" aria-labelledby="lbl-numeros">
<button type="button" class="tap" onClick="{%menos%}" disabled="{%menosOff%}" aria-label="Un numéro de moins"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10"/></svg></button>
<output aria-live="polite">{%numeros%}</output>
<button type="button" class="tap mas" onClick="{%mas%}" disabled="{%masOff%}" aria-label="Un numéro de plus"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10M9 4v10"/></svg></button>
</div>
</div>
<div class="ctrl c-cuota">
<span class="ctrl-l" id="lbl-cuota">Cotisation par numéro</span>
<div class="chips" role="group" aria-labelledby="lbl-cuota">
<sc-for list="{%cuotas%}" as="c">
<button type="button" class="chip tap" onClick="{%c.pick%}" aria-pressed="{%c.pressed%}">{%c.label%}</button>
</sc-for>
<label class="otro" data-estado="{%otroEstado%}"><span aria-hidden="true">RD$</span><input id="otro-monto" type="text" inputmode="numeric" autocomplete="off" maxlength="12" placeholder="Autre montant" aria-label="Autre montant, en pesos" aria-describedby="otro-msg" aria-invalid="{%otroMal%}" value="{%otroTxt%}" onChange="{%cambiaOtro%}"></label>
</div>
<p id="otro-msg" class="msg" aria-live="polite">{%otroMsg%}</p>
</div>
<div class="ctrl c-freq">
<span class="ctrl-l" id="lbl-freq">Fréquence</span>
<div class="chips chips-3" role="group" aria-labelledby="lbl-freq">
<sc-for list="{%freqs%}" as="q">
<button type="button" class="chip tap" onClick="{%q.pick%}" aria-pressed="{%q.pressed%}">{%q.label%}</button>
</sc-for>
</div>
<p class="ctrl-n">{%freqNota%}</p>
</div>
<div class="ctrl c-fecha">
<label class="ctrl-l" for="primer-cobro">Premier versement</label>
<input id="primer-cobro" type="date" value="{%inicio%}" min="{%hoyIso%}" aria-describedby="fecha-msg" aria-invalid="{%fechaMal%}" onChange="{%cambiaFecha%}">
<p id="fecha-msg" class="msg" aria-live="polite">{%fechaMsg%}</p>
</div>
<div class="ctrl ctrl-fila c-com">
<span class="ctrl-l" id="lbl-com">Commission de l’organisateur<span class="ctrl-n">Sur chaque versement, de 0 % à 10 %</span></span>
<div class="paso" role="group" aria-labelledby="lbl-com">
<button type="button" class="tap" onClick="{%comMenos%}" disabled="{%comMenosOff%}" aria-label="Réduire la commission"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10"/></svg></button>
<output aria-live="polite">{%comision%} %</output>
<button type="button" class="tap mas" onClick="{%comMas%}" disabled="{%comMasOff%}" aria-label="Augmenter la commission"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10M9 4v10"/></svg></button>
</div>
</div>
<div class="notas">
<p>{%notaTotal%}</p>
<p>{%notaComision%}</p>
</div>
</div>
</div>
</div>
</div>
</section>

<!-- b) Metas -->
<section id="metas" class="oscuro metas">
<div class="w">
<h2 class="t2">À quoi servira votre san ?</h2>
<div class="metas-chips" role="group" aria-label="Choisissez votre objectif">
<sc-for list="{%metas%}" as="g">
<button type="button" class="meta tap" onClick="{%g.pick%}" aria-pressed="{%g.pressed%}"><svg aria-hidden="true" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="{%g.icon%}"/></svg>{%g.label%}</button>
</sc-for>
</div>
<p class="meta-frase" aria-live="polite">{%fraseMetaA%} <span class="con-misan">Avec MiSan.</span></p>
<a href="#como-funciona" class="enlace">Voyez comment ça marche<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 3v12M4 10l5 5 5-5"/></svg></a>
</div>
</section>

<!-- c) Cómo funciona: tres pasos, la película (con pausa) y los vídeos -->
<section id="como-funciona" class="como" data-fijo="como"></section>

<!-- d) Lo que MiSan hace por tu san -->
<section id="fortalezas" class="hace" data-fijo="hace"></section>

<!-- e) Lo que MiSan es y lo que no es (confianza y reglas, juntas) -->
<section id="confianza" class="oscuro confia" data-fijo="confianza"></section>

<!-- f) ¿Para quién es? -->
<section id="para-quien" class="quien" data-fijo="quien"></section>

<!-- g) Planes -->
<section id="planes" class="planes">
<div class="w">
<h2 class="t2">Aujourd’hui, MiSan est gratuit.</h2>
<div class="planes-filas">
<div class="plan plan-ya">
<h3>Maintenant : gratuit, sans carte.</h3>
<p>Préparez votre san, invitez et tenez les comptes.</p>
<a href="{%urlNuevo%}" class="boton tap" data-cta>Préparez un san gratuit<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h12M10 4l5 5-5 5"/></svg></a>
</div>
<div class="plan">
<h3>Plus tard</h3>
<p>Il y aura des formules pour qui gère plusieurs sans ou en vit. Votre premier san restera gratuit.</p>
</div>
</div>
<ul class="promesas" data-fijo="promesas"></ul>
</div>
</section>

<!-- h) Preguntas -->
<section id="preguntas" class="preguntas">
<div class="w">
<h2 class="t2">Vos questions</h2>
<div class="temas" role="group" aria-label="Thèmes des questions">
<sc-for list="{%grupos%}" as="g">
<button type="button" class="tema tap" onClick="{%g.pick%}" aria-pressed="{%g.pressed%}">{%g.label%}</button>
</sc-for>
</div>
<div class="faq-cols">
<div class="faq-col">
<sc-for list="{%faqA%}" as="f">
<div class="faq">
<button type="button" class="faq-q" onClick="{%f.toggle%}" aria-expanded="{%f.expanded%}"><span>{%f.q%}</span><span class="faq-i" aria-hidden="true"><svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M8 3v10M3 8h10"/></svg></span></button>
<sc-if value="{%f.open%}"><p class="faq-a">{%f.a%}</p></sc-if>
</div>
</sc-for>
</div>
<div class="faq-col faq-col2">
<sc-for list="{%faqB%}" as="f">
<div class="faq">
<button type="button" class="faq-q" onClick="{%f.toggle%}" aria-expanded="{%f.expanded%}"><span>{%f.q%}</span><span class="faq-i" aria-hidden="true"><svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M8 3v10M3 8h10"/></svg></span></button>
<sc-if value="{%f.open%}"><p class="faq-a">{%f.a%}</p></sc-if>
</div>
</sc-for>
</div>
</div>
</div>
</section>

<!-- i) Cierre: lo que salió de tu visita y el botón -->
<section id="cierre" class="oscuro cierre">
<div class="w">
<p class="cierre-t">{%cierreTxt%}</p>
<a href="{%urlNuevo%}" class="boton boton-claro tap" data-cta>Préparez un san gratuit<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h12M10 4l5 5-5 5"/></svg></a>
<p class="micro">Connexion par e-⁠mail · sans mot de passe · sans carte</p>
<p class="ya">Vous avez déjà un compte ? <a href="https://app.misan.do/">Se connecter</a></p>
<p class="lema" data-fijo="lema"></p>
</div>
</section>

</main>
<footer class="oscuro pie" data-fijo="pie"></footer>
<div class="barra" role="region" aria-label="Votre san">
<p class="barra-t" aria-hidden="true"><span class="barra-1">{%barra1%}</span><span class="barra-2">À vous : {%teLlegan%}</span></p>
<a href="{%urlNuevo%}" class="boton tap" data-ctx="barra">Préparez votre san</a>
</div>
</div>
`;
  /* PRE: solo cuando se regenera #app desde la plantilla (ver LEEME.md). Las fechas y el enlace con datos salen sin
     calcular: en la página ya pintada no queda una fecha vieja (se calculan con JS al abrir). */
  var PRE = window.__MISAN_PRE__ === true;

  /* ---------- estado ---------- */
  var state = { meta: 0, grupo: 0, abierta: 0, numeros: 10, cuota: 1000, modo: 'atajo', otro: '', freq: 'quincenal', miTurno: 7, inicio: '', comision: 0 };
  function setState(p) { for (var k in p) { state[k] = p[k]; } render(); }

  var NOMBRES = ['Elena M.', 'Ramón T.', 'Yudelka P.', 'Carlos D.', 'Marisol R.', 'Luis F.', 'Ana G.', 'Pedro S.', 'Rosa V.', 'Miguel A.', 'Carmen L.', 'José B.', 'Patricia N.', 'Rafael C.', 'Juana E.', 'Manuel H.', 'Altagracia K.', 'Francisco O.', 'Daniela J.', 'Wilson Q.'];
  var MESES = [tr('janvier'), tr('février'), tr('mars'), tr('avril'), tr('mai'), tr('juin'), tr('juillet'), tr('août'), tr('septembre'), tr('octobre'), tr('novembre'), tr('décembre')];
  var MESES_C = [tr('janv.'), tr('févr.'), tr('mars'), tr('avr.'), tr('mai'), tr('juin'), tr('juil.'), tr('août'), tr('sept.'), tr('oct.'), tr('nov.'), tr('déc.')];
  var DIAS = [tr('dimanche'), tr('lundi'), tr('mardi'), tr('mercredi'), tr('jeudi'), tr('vendredi'), tr('samedi')];
  var APP = 'https://app.misan.do/';
  function miles(n) { return n.toLocaleString('en-US'); }
  function rd(n) { return 'RD$' + miles(n); }
  function dos(n) { return (n < 10 ? '0' : '') + n; }
  function iso(d) { return d.getFullYear() + '-' + dos(d.getMonth() + 1) + '-' + dos(d.getDate()); }
  var L = document.documentElement.lang.slice(0, 2);
  /* el día en una fecha: solo el francés cambia el 1 («1er»); el inglés lleva ordinal cuando va suelto («the 15th») */
  function dia(n) { return L === 'fr' && n === 1 ? '1er' : String(n); }
  function ord(n) { return L !== 'en' ? dia(n) : n + (n > 10 && n < 14 ? 'th' : ({ 1: 'st', 2: 'nd', 3: 'rd' })[n % 10] || 'th'); }
  function largo(d) { return tr('{d} {m} {a}', { d: dia(d.getDate()), m: MESES[d.getMonth()], a: d.getFullYear() }); }
  function corta(d) { return tr('{d} {m}', { d: dia(d.getDate()), m: MESES_C[d.getMonth()] }); }

  /* Las MISMAS reglas de fechas que la app (lib/calculadora.dart, calendarioDeCalculadora, y lib/datos.dart,
     fechasDePago): semanal, el mismo día de la semana; mensual, el mismo día del mes (o el último, si el mes no lo
     tiene); quincenal, ese día y el de 15 días después (o antes), con el 31 contado como 30. */
  function diasDe(freq, primero) {
    if (freq === 'mensual') return [primero.getDate()];
    var d = Math.min(primero.getDate(), 30);
    return d <= 15 ? [d, d + 15] : [d - 15, d];
  }
  function fechasDePago(freq, primero, n) {
    var r = [], ini = new Date(primero.getFullYear(), primero.getMonth(), primero.getDate()), i;
    if (freq === 'semanal') {
      for (i = 0; i < n; i++) r.push(new Date(ini.getFullYear(), ini.getMonth(), ini.getDate() + 7 * i));
      return r;
    }
    var dias = diasDe(freq, ini), y = ini.getFullYear(), m = ini.getMonth();
    while (r.length < n) {
      var ultimo = new Date(y, m + 1, 0).getDate(), previo = 0;
      for (i = 0; i < dias.length; i++) {
        var f = new Date(y, m, Math.min(dias[i], ultimo));
        if (previo && f.getTime() === previo) continue;
        previo = f.getTime();
        if (f >= ini && r.length < n) r.push(f);
      }
      m++; if (m > 11) { m = 0; y++; }
    }
    return r;
  }

  /* ---------- valores ---------- */
  function renderVals() {
    var s = state;
    var n = s.numeros, k = Math.min(s.miTurno, n), pct = s.comision;
    /* cuota: un atajo, o «Otro monto» (entero de 1 a 9,999,999; se aceptan comas y espacios) */
    var enOtro = s.modo === 'otro';
    var otroLimpio = String(s.otro || '').replace(/^\s*RD\$?/i, '').replace(/[,\s]/g, '');
    var otroN = /^\d+$/.test(otroLimpio) && +otroLimpio >= 1 && +otroLimpio <= 9999999 ? +otroLimpio : null;
    var c = enOtro ? otroN : s.cuota;
    var okC = c !== null;

    /* primer cobro: por defecto, dentro de una semana (como la calculadora de la app); nunca antes de hoy */
    var ahora = new Date();
    var hoy = new Date(ahora.getFullYear(), ahora.getMonth(), ahora.getDate());
    var primero = new Date(hoy.getFullYear(), hoy.getMonth(), hoy.getDate() + 7);
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s.inicio || '');
    if (m) primero = new Date(+m[1], +m[2] - 1, +m[3]);
    var pasada = primero < hoy;
    var okF = !PRE && !pasada;
    var fechas = okF ? fechasDePago(s.freq, primero, n) : [];

    /* las cuentas al cobrar, como la app (ResultadoCalculadora): tu turno, menos tu cuota y, si hay, la comisión */
    var turno = okC ? c * n : 0;
    var comFecha = okC ? Math.floor(turno * pct / 100) : 0;
    var llegan = okC ? turno - c - (pct > 0 ? comFecha : 0) : 0;
    var ok = okC && okF;

    var turnos = [];
    for (var i = 1; i <= n; i++) {
      var mio = i === k, nombre = NOMBRES[i - 1];
      var f = fechas[i - 1];
      var colsCel = n <= 5 ? n : (n <= 10 ? Math.ceil(n / 2) : 5), colsPc = n <= 10 ? n : Math.ceil(n / 2);
      turnos.push({
        num: dos(i), mio: mio, pressed: String(mio),
        fecha: f ? (mio ? corta(f) : corta(f)) : '',
        cls: (i < k ? 'antes' : (mio ? 'tu' : 'despues')) + (i % colsCel === 0 ? ' fin-cel' : '') + (i % colsPc === 0 ? ' fin-pc' : ''),
        quien: mio ? ', ' : ', ' + nombre + (f ? ', ' : ''),
        pick: (function (num) { return function () { setState({ miTurno: num }); }; })(i)
      });
    }
    var antesN = NOMBRES.slice(0, k - 1);
    var antesTxt = antesN.length === 0 ? tr('Vous passez en premier : vous recevez à la première date.')
      : tr('Avant vous : {q}.', { q: antesN.length === 1 ? antesN[0]
        : (antesN.length <= 3 ? tr('{a} et {b}', { a: antesN.slice(0, -1).join(', '), b: antesN[antesN.length - 1] })
          : tr('{a} et {n} autres', { a: antesN.slice(0, 2).join(', '), n: antesN.length - 2 })) });

    var FREQ = { semanal: tr('Par semaine'), quincenal: tr('2 fois par mois'), mensual: tr('Par mois') };
    var CADA = { semanal: tr('chaque semaine'), quincenal: tr('deux fois par mois'), mensual: tr('chaque mois') };
    var freqNota = '';
    if (okF) {
      var dd = diasDe(s.freq, primero);
      freqNota = s.freq === 'semanal' ? tr('Un versement chaque {d}.', { d: DIAS[primero.getDay()] })
        : (s.freq === 'mensual' ? tr('Un versement par mois, le {d}.', { d: ord(dd[0]) })
          : tr('Deux versements par mois, le {d} et le {e}.', { d: ord(dd[0]), e: ord(dd[1]) }));
    }

    var notaCobro = !ok ? '' : (pct > 0
      ? tr('Votre tour vaut {t}. Ce jour-là, vous ne payez pas votre cotisation de {c} et la commission de {m} est déduite.', { t: rd(turno), c: rd(c), m: rd(comFecha) })
      : tr('Votre tour vaut {t}. Ce jour-là, vous ne payez pas votre cotisation de {c}.', { t: rd(turno), c: rd(c) }));
    var notaComision = pct === 0
      ? tr('Sans commission, vous recevez autant que vous versez : seule change la date de votre tour. Si l’organisateur prend une commission, tout le monde la voit avant d’entrer.')
      : (okC ? tr('Avec {p} % de commission, {m} sont déduits de chaque tour, sauf celui de l’organisateur : {m} × {n} = {t} sur tout le san. Tout le monde la voit avant d’entrer.',
        { p: pct, m: rd(comFecha), n: n - 1, t: rd(comFecha * (n - 1)) }) : '');
    var notaTotal = !ok ? '' : tr('Sur tout le san, vous versez {t}, en {n} cotisations. Le dernier versement est le {f}.', { t: rd(c * n), n: n, f: largo(fechas[n - 1]) });

    /* «Arma tu san gratis» abre la app con estos datos (la app rellena «Nuevo san»; si no los entiende, lo abre vacío) */
    var urlNuevo = APP + '#/nuevo' + (ok ? '?cuota=' + c + '&numeros=' + n + '&frecuencia=' + s.freq + '&primero=' + iso(primero) : '');

    var METAS = [
      [tr('Le mariage'), tr('Votre san pour le mariage : versement le {f}.'), tr('Mettez de côté pour votre mariage sans emprunter.'), 'M4 14.5a5 5 0 1 0 10 0a5 5 0 1 0 -10 0 M10 14.5a5 5 0 1 0 10 0a5 5 0 1 0 -10 0 M7.2 7.5 9 5l1.8 2.5'],
      [tr('Les études'), tr('Votre san pour les études : versement le {f}.'), tr('Mettez de côté pour les études sans emprunter.'), 'M2 9.5 12 4.5l10 5-10 5z M6 11.5v4.5c0 1.6 2.7 3 6 3s6-1.4 6-3v-4.5 M21.5 9.7v5.3'],
      [tr('Les vacances'), tr('Votre san pour les vacances : versement le {f}.'), tr('Mettez de côté pour vos vacances sans emprunter.'), 'M2.5 14.5h19l-2.6 5H5.1z M5.5 14.5v-4h13v4 M8 10.5v-3h5v3 M9.5 7.5V4.5h2v3 M8 12.5h.01 M12 12.5h.01 M16 12.5h.01'],
      [tr('L’apport pour la voiture'), tr('Votre san pour la voiture : versement le {f}.'), tr('Réunissez l’apport de votre voiture sans emprunter.'), 'M5 17.5H3.5v-4.5l2-5h13l2 5v4.5H19 M9 17.5h6 M3.5 13h17 M5 17.5a2 2 0 1 0 4 0a2 2 0 1 0 -4 0 M15 17.5a2 2 0 1 0 4 0a2 2 0 1 0 -4 0'],
      [tr('La maison'), tr('Votre san pour la maison : versement le {f}.'), tr('Mettez de côté pour votre maison sans emprunter.'), 'M3 11.5 12 4l9 7.5 M5.5 9.5V20h13V9.5 M10 20v-5.5h4V20'],
      [tr('Décembre'), tr('Votre san de décembre : versement le {f}.'), tr('Arrivez en décembre avec votre argent de côté.'), 'M3.5 8.5h17v4h-17z M5 12.5V20h14v-7.5 M12 8.5V20 M12 8.5C10.5 5 7 4.5 7 6.6 7 8.2 9.5 8.5 12 8.5c2.5 0 5-.3 5-1.9 0-2.1-3.5-1.6-5 1.9'],
      [tr('Le commerce'), tr('Votre san pour le commerce : versement le {f}.'), tr('Mettez de côté pour votre commerce sans emprunter.'), 'M4 9.5 5.5 4.5h13L20 9.5 M4 9.5a2.67 2.67 0 0 0 5.33 0 2.67 2.67 0 0 0 5.34 0 2.67 2.67 0 0 0 5.33 0 M5.5 12v8h13v-8 M10 20v-5h4v5']
    ];
    var meta = METAS[s.meta];

    var GRUPOS = [
      [tr('L’argent'), [
        [tr('MiSan garde-t-il ou déplace-t-il l’argent ?'), tr('Non. Chaque paiement va directement d’une personne à une autre, comme toujours. MiSan ne fait que noter.')],
        [tr('MiSan est-il une banque, une coopérative ou un organisme de crédit ?'), tr('Non. MiSan tient seulement les notes du san. Il ne prête pas, ne garde pas d’argent et ne garantit aucun paiement.')],
        [tr('Alors, comment paie-t-on ?'), tr('Comme vous le faites déjà : virement, espèces ou ce que vous décidez. La personne qui paie le marque et, si elle a un justificatif, peut ajouter la photo ; celle qui reçoit confirme.')],
        [tr('Et la commission de l’organisateur ?'), tr('Si l’organisateur prend une commission (de 1 % à 10 % de chaque versement), tout le monde la voit avant d’entrer. Elle est fixée avant l’arrivée des participants et ne peut plus changer ensuite. L’organisateur ne la prend pas sur son propre tour, et MiSan ne garde rien.')],
        [tr('Et si quelqu’un ne paie pas ?'), tr('Tout le monde voit qui est à jour et qui ne l’est pas. MiSan ne réclame rien à personne et ne garantit aucun paiement : n’entrez que dans des sans de gens que vous connaissez.')],
        [tr('Et si quelqu’un reçoit son versement puis arrête de payer ?'), tr('Son retard est visible par tous, et l’organisateur peut lui envoyer un rappel par WhatsApp. La suite, c’est le groupe qui la décide : MiSan ne recouvre pas de dettes.')],
        [tr('Le justificatif prouve-t-il que l’argent est arrivé ?'), tr('Non. C’est une photo, elle peut être erronée. La personne qui reçoit doit vérifier sa banque avant de confirmer.')]
      ]],
      [tr('Le san'), [
        [tr('Qu’est-ce qu’un san ?'), tr('Un groupe verse une cotisation fixe à intervalles réguliers et, à tour de rôle, chaque personne reçoit le total. C’est une tontine, appelée aussi sol en Haïti.')],
        [tr('Qui peut préparer un san ?'), tr('Toute personne qui a un compte. Elle fixe la cotisation, les dates et les numéros, et invite les autres.')],
        [tr('Puis-je avoir plusieurs numéros ?'), tr('Oui. Vous payez et recevez pour chacun de vos numéros.')],
        [tr('Comment décide-t-on qui passe en premier ?'), tr('Le groupe se met d’accord. L’organisateur attribue les tours ou les tire au sort.')],
        [tr('Puis-je reprendre mon san depuis Excel ou un cahier ?'), tr('Oui, même s’il a déjà commencé. Vous pouvez importer votre liste Excel ou la saisir en préparant le san.')],
        [tr('Les dates doivent-elles être fixes ?'), tr('Non. Chaque semaine, deux fois par mois, chaque mois ou aux dates choisies par le groupe.')]
      ]],
      [tr('Votre compte'), [
        [tr('Comment me connecter ?'), tr('Avec votre e-⁠mail. Vous recevez un code à 6 chiffres ; aucun mot de passe à retenir.')],
        [tr('Mes proches doivent-ils télécharger quelque chose ou créer un compte ?'), tr('Rien à télécharger : ils entrent avec le lien que vous leur envoyez, depuis le navigateur du téléphone. La première fois, ils saisissent leur e-⁠mail et le code reçu.')],
        [tr('Qui voit mes données ?'), tr('Les personnes de votre san voient votre nom, votre tour et si vos paiements sont envoyés ou confirmés. Votre compte de versement est visible par qui doit vous payer. Votre e-⁠mail n’est pas affiché.')],
        [tr('Vendez-vous mes données ?'), tr('Non. Elles servent seulement à faire fonctionner le san, et une copie chiffrée est enregistrée chaque nuit.')],
        [tr('Puis-je effacer mon compte ?'), tr('Oui, depuis votre profil, si vous n’avez ni san en cours ni paiement à clore.')],
        [tr('Fonctionne-t-il sans Internet ?'), tr('Il faut Internet pour enregistrer les paiements.')],
        [tr('Que faire si quelque chose ne colle pas ?'), tr('Dans l’appli, il y a « Signaler un problème ». Vous pouvez aussi écrire à soporte@misan.do.')],
        [tr('Comment vous contacter ?'), tr('Pour une question ou une proposition commerciale, écrivez à info@misan.do.')],
        [tr('Faut-il être majeur ?'), tr('Oui, 18 ans ou plus.')]
      ]]
    ];
    var grupos = GRUPOS.map(function (g, i) {
      return { label: g[0], pressed: String(s.grupo === i), pick: function () { setState({ grupo: i, abierta: 0 }); } };
    });
    var faq = GRUPOS[s.grupo][1].map(function (f, i) {
      var open = s.abierta === i;
      return { q: f[0], a: f[1], open: open, expanded: String(open), toggle: function () { setState({ abierta: open ? -1 : i }); } };
    });
    var mitad = Math.ceil(faq.length / 2);

    return {
      resumen: tr('Exemple : {n} numéros à {c}, {cada}', { n: n, c: okC ? rd(c) : 'RD$—', cada: CADA[s.freq] }),
      colsCel: n <= 5 ? n : (n <= 10 ? Math.ceil(n / 2) : 5),
      colsPc: n <= 10 ? n : Math.ceil(n / 2),
      turnos: turnos,
      antesTxt: antesTxt,
      resL: tr('Vous êtes au tour {k} sur {n}. Versement le', { k: k, n: n }),
      fechaCobro: ok ? largo(fechas[k - 1]) : '—',
      teLleganN: ok ? miles(llegan) : '—',
      teLlegan: ok ? rd(llegan) : '—',
      notaCobro: notaCobro,
      urlNuevo: urlNuevo,
      barra1: tr('Tour {n}', { n: dos(k) }) + (ok ? ' · ' + tr('{f} {a}', { f: corta(fechas[k - 1]), a: fechas[k - 1].getFullYear() }) : ''),
      /* datos */
      numeros: n,
      menosOff: n <= 4,
      masOff: n >= 20,
      menos: function () { var nn = Math.max(4, n - 1); setState({ numeros: nn, miTurno: Math.min(s.miTurno, nn) }); },
      mas: function () { setState({ numeros: Math.min(20, n + 1) }); },
      cuotas: [500, 1000, 2000, 5000].map(function (v) {
        return { label: rd(v), pressed: String(!enOtro && c === v), pick: function () { setState({ cuota: v, modo: 'atajo', otro: '' }); } };
      }),
      otroTxt: otroN !== null ? miles(otroN) : String(s.otro || ''),
      otroEstado: !enOtro ? 'vacio' : (okC ? 'ok' : 'mal'),
      otroMal: String(enOtro && !okC),
      otroMsg: enOtro && !okC ? tr('Indiquez la cotisation par numéro, en pesos (de 1 à 9,999,999).') : '',
      cambiaOtro: function (ev) { setState({ otro: ev && ev.target ? ev.target.value : '', modo: 'otro' }); },
      freqs: ['semanal', 'quincenal', 'mensual'].map(function (f) {
        return { label: FREQ[f], pressed: String(s.freq === f), pick: function () { setState({ freq: f }); } };
      }),
      freqNota: freqNota,
      inicio: PRE ? '' : iso(primero),
      hoyIso: PRE ? null : iso(hoy),
      fechaMal: String(pasada && !PRE),
      fechaMsg: pasada && !PRE ? tr('Cette date est passée. Choisissez aujourd’hui ou plus tard pour le premier versement.') : '',
      cambiaFecha: function (ev) { setState({ inicio: ev && ev.target ? ev.target.value : '' }); },
      comision: pct,
      comMenosOff: pct <= 0,
      comMasOff: pct >= 10,
      comMenos: function () { setState({ comision: Math.max(0, pct - 1) }); },
      comMas: function () { setState({ comision: Math.min(10, pct + 1) }); },
      notaTotal: notaTotal,
      notaComision: notaComision,
      /* metas y cierre */
      metas: METAS.map(function (mm, i) {
        return { label: mm[0], icon: mm[3], pressed: String(s.meta === i), pick: function () { setState({ meta: i }); } };
      }),
      fraseMetaA: meta[2],
      cierreTxt: ok ? meta[1].replace('{f}', largo(fechas[k - 1])) : tr('Les comptes, sous les yeux de tous.'),
      /* preguntas */
      grupos: grupos,
      faqA: faq.slice(0, mitad),
      faqB: faq.slice(mitad)
    };
  }

  /* ---------- motor mínimo de plantilla: {%x%}, sc-for, sc-if ---------- */
  var TOK = /(<sc-for\b[^>]*>|<\/sc-for>|<sc-if\b[^>]*>|<\/sc-if>)/;
  function parse(src) {
    var parts = src.split(TOK), root = { kids: [] }, stack = [root];
    parts.forEach(function (t) {
      var top = stack[stack.length - 1], m;
      if ((m = /^<sc-for\b[^>]*\blist="\{%([^%]+)%\}"[^>]*\bas="(\w+)"/.exec(t))) {
        var n = { t: 'for', list: m[1].trim(), as: m[2], kids: [] }; top.kids.push(n); stack.push(n);
      } else if ((m = /^<sc-if\b[^>]*\bvalue="\{%([^%]+)%\}"/.exec(t))) {
        var n2 = { t: 'if', val: m[1].trim(), kids: [] }; top.kids.push(n2); stack.push(n2);
      } else if (t === '</sc-for>' || t === '</sc-if>') {
        stack.pop();
      } else if (t) {
        top.kids.push(t);
      }
    });
    return root;
  }
  var AST = parse(TPL);
  var handlers;
  function esc(v) { return String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
  function look(scope, path) {
    var v = scope;
    path.split('.').forEach(function (k) { v = (v == null) ? v : v[k]; });
    return v;
  }
  function fill(txt, scope) {
    txt = txt.replace(/\son(Click|Change)="\{%([^%]+)%\}"/g, function (_, ev, p) {
      handlers.push(look(scope, p.trim()));
      return ' ' + (ev === 'Click' ? 'data-h' : 'data-hc') + '="' + (handlers.length - 1) + '"';
    });
    txt = txt.replace(/\s([\w-]+)="\{%([^%]+)%\}"/g, function (all, name, p) {
      var v = look(scope, p.trim());
      if (v === true) return ' ' + name + '=""';
      if (v === false || v == null) return '';
      return all;
    });
    return txt.replace(/\{%([^%]+)%\}/g, function (_, p) {
      var v = look(scope, p.trim());
      return v == null ? '' : esc(v);
    });
  }
  function out(node, scope) {
    if (typeof node === 'string') return fill(node, scope);
    var html = '';
    if (node.t === 'for') {
      (look(scope, node.list) || []).forEach(function (it) {
        var sc = Object.create(scope); sc[node.as] = it;
        node.kids.forEach(function (k) { html += out(k, sc); });
      });
    } else if (node.t === 'if') {
      if (look(scope, node.val)) node.kids.forEach(function (k) { html += out(k, scope); });
    } else {
      node.kids.forEach(function (k) { html += out(k, scope); });
    }
    return html;
  }

  /* ---------- morph: actualiza el DOM sin recrear lo que no cambió ---------- */
  function sync(a, b) {
    var i, n;
    if (a.nodeType !== b.nodeType || a.nodeName !== b.nodeName) { a.parentNode.replaceChild(b.cloneNode(true), a); return; }
    if (a.nodeType === 3 || a.nodeType === 8) { if (a.nodeValue !== b.nodeValue) a.nodeValue = b.nodeValue; return; }
    if (a.nodeType === 1 && a.hasAttribute('data-fijo')) return; /* contenido fijo: solo está en #app */
    var aa = a.attributes, ba = b.attributes;
    for (i = aa.length - 1; i >= 0; i--) { n = aa[i].name; if (!b.hasAttribute(n)) a.removeAttribute(n); }
    for (i = 0; i < ba.length; i++) { if (a.getAttribute(ba[i].name) !== ba[i].value) a.setAttribute(ba[i].name, ba[i].value); }
    if (a.nodeName === 'INPUT' && a !== document.activeElement && a.value !== b.getAttribute('value')) { a.value = b.getAttribute('value') || ''; }
    var ac = a.childNodes, bc = b.childNodes;
    for (i = 0; i < bc.length; i++) {
      if (i < ac.length) sync(ac[i], bc[i]); else a.appendChild(bc[i].cloneNode(true));
    }
    while (ac.length > bc.length) a.removeChild(a.lastChild);
  }
  var tpl = document.createElement('template');
  function render() {
    handlers = [];
    tpl.innerHTML = out(AST, renderVals());
    var nuevo = tpl.content;
    var ac = app.childNodes, bc = nuevo.childNodes, i;
    for (i = 0; i < bc.length; i++) { if (i < ac.length) sync(ac[i], bc[i]); else app.appendChild(bc[i].cloneNode(true)); }
    while (ac.length > bc.length) app.removeChild(app.lastChild);
  }

  app.addEventListener('click', function (ev) {
    var el = ev.target.closest ? ev.target.closest('[data-h]') : null;
    if (el && app.contains(el)) { var h = handlers[+el.getAttribute('data-h')]; if (h) h(ev); }
  });
  app.addEventListener('input', function (ev) {
    var el = ev.target.closest ? ev.target.closest('[data-hc]') : null;
    if (el) { var h = handlers[+el.getAttribute('data-hc')]; if (h) h(ev); }
  });
  app.addEventListener('focusout', function (ev) {
    if (ev.target && ev.target.id === 'otro-monto') { setTimeout(render, 0); }
  });
  render();
})();

/* Celular: la barra de abajo («Arma tu san gratis», con tu turno y lo que te llega) aparece cuando no se ve ningún
   otro botón para armar el san, y se esconde cuando hay uno en pantalla. */
(function () {
  'use strict';
  var d = document.documentElement;
  if (!('IntersectionObserver' in window)) return;
  var vistos = [];
  var io = new IntersectionObserver(function (es) {
    es.forEach(function (e) {
      var i = vistos.indexOf(e.target);
      if (e.isIntersecting && i < 0) vistos.push(e.target);
      if (!e.isIntersecting && i >= 0) vistos.splice(i, 1);
    });
    d.classList.toggle('con-barra', vistos.length === 0);
  }, { threshold: 0.5 });
  [].forEach.call(document.querySelectorAll('[data-cta]'), function (el) { io.observe(el); });
})();

/* Vídeos de «Cómo funciona»: en computadora sale el horizontal si lo hay; en celular, el vertical. Nada se descarga
   hasta tocar. Si un vídeo no carga, se dice y se puede intentar otra vez. */
(function () {
  'use strict';
  var v = document.getElementById('vd-video'), b = document.getElementById('vd-play'), err = document.getElementById('vd-error');
  if (!v || !b) return;
  var escena = v.parentNode;
  var items = [].slice.call(document.querySelectorAll('.vd-item'));
  var pc = window.matchMedia ? matchMedia('(min-width:1024px)') : { matches: false };
  var quieto = !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
  var fallo = false;
  /* Subtítulos: solo los vídeos con data-sub-*. En /en/ y /fr/ salen encendidos (los vídeos están en español); en la página
     en español quedan apagados, porque el vídeo ya lleva sus letras dentro de la imagen. */
  var idioma = (document.documentElement.lang || 'es').slice(0, 2), actual = null;
  var idiomas = [['es', 'Español'], ['en', 'English'], ['fr', 'Français']];
  /* encima de las letras de la imagen (vertical) o debajo de ellas, en su mitad izquierda (horizontal) */
  function coloca(pista) {
    var h = v.classList.contains('vd-h');
    [].forEach.call(pista.cues || [], function (c) {
      c.snapToLines = false;
      c.line = h ? 90.5 : 82.5;
      if (h) { c.position = 29; c.size = 54; }
    });
  }
  function subtitulos(it) {
    [].slice.call(v.querySelectorAll('track')).forEach(function (x) { x.track.mode = 'disabled'; v.removeChild(x); });
    idiomas.forEach(function (i) {
      var url = it.getAttribute('data-sub-' + i[0]);
      if (!url) return;
      var p = document.createElement('track');
      p.kind = 'subtitles';
      p.srclang = i[0];
      p.label = i[1];
      p.default = i[0] === idioma && idioma !== 'es';
      p.addEventListener('load', function () { coloca(p.track); });
      p.src = url;
      v.appendChild(p);
      /* pasar antes por «hidden» marca la pista como decidida aquí: así el navegador no enciende otra por su cuenta */
      p.track.mode = 'hidden';
      p.track.mode = p.default ? 'showing' : 'disabled';
    });
  }
  v.controls = false; /* con JS, la carátula sale limpia: los controles aparecen al reproducir */
  function aviso(si) { fallo = si; if (err) err.hidden = !si; if (si) { b.hidden = false; v.controls = false; } }
  function tocar() {
    if (fallo) { aviso(false); v.load(); }
    v.controls = true;
    var p = v.play();
    if (p && p.catch) p.catch(function (e) { b.hidden = false; if (!e || e.name !== 'AbortError') aviso(true); });
  }
  function pon(it, reproducir) {
    var h = pc.matches ? it.getAttribute('data-hv') : null;
    var src = h || it.getAttribute('data-v');
    var caratula = h ? it.getAttribute('data-ph') : it.getAttribute('data-pv');
    var t = it.getAttribute('data-t');
    items.forEach(function (x) { x.setAttribute('aria-pressed', x === it ? 'true' : 'false'); });
    v.classList.toggle('vd-h', !!h);
    if (v.getAttribute('src') !== src) { v.pause(); aviso(false); v.setAttribute('poster', caratula); v.setAttribute('src', src); v.load(); b.hidden = false; }
    if (it !== actual) { actual = it; subtitulos(it); }
    v.setAttribute('aria-label', tr('Vidéo en espagnol : {t}', { t: t }));
    b.setAttribute('aria-label', tr('Lire : {t}', { t: t }));
    if (reproducir) {
      if (!pc.matches && escena.scrollIntoView) escena.scrollIntoView({ block: 'center', behavior: quieto ? 'auto' : 'smooth' });
      tocar();
    }
  }
  /* el peso del vídeo completo, según el que se va a ver aquí */
  items.forEach(function (it) {
    var peso = it.querySelector('.vd-peso');
    if (peso && it.getAttribute('data-mb-h') && pc.matches) peso.textContent = tr('{n} Mo', { n: it.getAttribute('data-mb-h') });
    it.addEventListener('click', function () { pon(it, true); });
  });
  b.addEventListener('click', tocar);
  if (err) err.addEventListener('click', tocar);
  v.addEventListener('error', function () { aviso(true); });
  v.addEventListener('play', function () { b.hidden = true; aviso(false); });
  v.addEventListener('ended', function () { b.hidden = false; });
  if (items.length) pon(items[0], false);
})();
