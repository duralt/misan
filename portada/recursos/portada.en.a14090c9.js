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
<h2 class="hoja-t" id="lbl-turno">Tap your turn</h2>
<p class="hoja-ej">{%resumen%} · <a href="#datos">Change</a></p>
</div>
<div class="ronda" role="group" aria-labelledby="lbl-turno" style="--cols-cel: {%colsCel%}; --cols-pc: {%colsPc%}">
<sc-for list="{%turnos%}" as="t">
<button type="button" class="puesto tap {%t.cls%}" onClick="{%t.pick%}" aria-pressed="{%t.pressed%}"><span class="oculto">Turn </span><span class="p-num">{%t.num%}</span><sc-if value="{%t.mio%}"><span class="p-tu">You</span></sc-if><span class="oculto">{%t.quien%}</span><span class="p-fecha">{%t.fecha%}</span></button>
</sc-for>
</div>
<p class="antes-que">{%antesTxt%}</p>
<div class="res" aria-live="polite">
<p class="res-l">{%resL%}</p>
<p class="res-fecha">{%fechaCobro%}</p>
<p class="res-llegan">You get <span class="monto"><span class="rd">RD$</span>{%teLleganN%}</span></p>
<p class="res-nota">{%notaCobro%}</p>
</div>
<div class="accion">
<a href="{%urlNuevo%}" class="boton tap" data-cta>Set up your san free<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h12M10 4l5 5-5 5"/></svg></a>
<p class="micro">Sign in with your email · no password · no card</p>
</div>
<link data-fijo="hoja">
<link data-fijo="hoja">
<div class="datos" id="datos">
<h3 class="datos-t">Change your san’s details</h3>
<p class="datos-p">This is an example: in your san, you all agree on the contribution and the dates.</p>
<div class="ctrl ctrl-fila c-num">
<span class="ctrl-l" id="lbl-numeros">Numbers<span class="ctrl-n">One per date</span></span>
<div class="paso" role="group" aria-labelledby="lbl-numeros">
<button type="button" class="tap" onClick="{%menos%}" disabled="{%menosOff%}" aria-label="One number fewer"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10"/></svg></button>
<output aria-live="polite">{%numeros%}</output>
<button type="button" class="tap mas" onClick="{%mas%}" disabled="{%masOff%}" aria-label="One number more"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10M9 4v10"/></svg></button>
</div>
</div>
<div class="ctrl c-cuota">
<span class="ctrl-l" id="lbl-cuota">Contribution per number</span>
<div class="chips" role="group" aria-labelledby="lbl-cuota">
<sc-for list="{%cuotas%}" as="c">
<button type="button" class="chip tap" onClick="{%c.pick%}" aria-pressed="{%c.pressed%}">{%c.label%}</button>
</sc-for>
<label class="otro" data-estado="{%otroEstado%}"><span aria-hidden="true">RD$</span><input id="otro-monto" type="text" inputmode="numeric" autocomplete="off" maxlength="12" placeholder="Other amount" aria-label="Other amount, in pesos" aria-describedby="otro-msg" aria-invalid="{%otroMal%}" value="{%otroTxt%}" onChange="{%cambiaOtro%}"></label>
</div>
<p id="otro-msg" class="msg" aria-live="polite">{%otroMsg%}</p>
</div>
<div class="ctrl c-freq">
<span class="ctrl-l" id="lbl-freq">How often</span>
<div class="chips chips-3" role="group" aria-labelledby="lbl-freq">
<sc-for list="{%freqs%}" as="q">
<button type="button" class="chip tap" onClick="{%q.pick%}" aria-pressed="{%q.pressed%}">{%q.label%}</button>
</sc-for>
</div>
<p class="ctrl-n">{%freqNota%}</p>
</div>
<div class="ctrl c-fecha">
<label class="ctrl-l" for="primer-cobro">First payout</label>
<input id="primer-cobro" type="date" value="{%inicio%}" min="{%hoyIso%}" aria-describedby="fecha-msg" aria-invalid="{%fechaMal%}" onChange="{%cambiaFecha%}">
<p id="fecha-msg" class="msg" aria-live="polite">{%fechaMsg%}</p>
</div>
<div class="ctrl ctrl-fila c-com">
<span class="ctrl-l" id="lbl-com">Organizer’s commission<span class="ctrl-n">On each payout, from 0% to 10%</span></span>
<div class="paso" role="group" aria-labelledby="lbl-com">
<button type="button" class="tap" onClick="{%comMenos%}" disabled="{%comMenosOff%}" aria-label="Lower commission"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10"/></svg></button>
<output aria-live="polite">{%comision%}%</output>
<button type="button" class="tap mas" onClick="{%comMas%}" disabled="{%comMasOff%}" aria-label="Higher commission"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 9h10M9 4v10"/></svg></button>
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
<h2 class="t2">What’s your san for?</h2>
<div class="metas-chips" role="group" aria-label="Choose your goal">
<sc-for list="{%metas%}" as="g">
<button type="button" class="meta tap" onClick="{%g.pick%}" aria-pressed="{%g.pressed%}"><svg aria-hidden="true" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="{%g.icon%}"/></svg>{%g.label%}</button>
</sc-for>
</div>
<p class="meta-frase" aria-live="polite">{%fraseMetaA%} <span class="con-misan">With MiSan.</span></p>
<a href="#como-funciona" class="enlace">See how it works<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 3v12M4 10l5 5 5-5"/></svg></a>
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
<h2 class="t2">Today, MiSan is free.</h2>
<div class="planes-filas">
<div class="plan plan-ya">
<h3>Now: free, no card.</h3>
<p>Set up your san, invite people and keep track.</p>
<a href="{%urlNuevo%}" class="boton tap" data-cta>Set up your san free<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h12M10 4l5 5-5 5"/></svg></a>
</div>
<div class="plan">
<h3>Later on</h3>
<p>There will be plans for people who run several sans or do it for a living. Your first san will still be free.</p>
</div>
</div>
<ul class="promesas" data-fijo="promesas"></ul>
</div>
</section>

<!-- h) Preguntas -->
<section id="preguntas" class="preguntas">
<div class="w">
<h2 class="t2">Questions</h2>
<div class="temas" role="group" aria-label="Question topics">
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
<a href="{%urlNuevo%}" class="boton boton-claro tap" data-cta>Set up your san free<svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9h12M10 4l5 5-5 5"/></svg></a>
<p class="micro">Sign in with your email · no password · no card</p>
<p class="ya">Already have an account? <a href="https://app.misan.do/">Sign in</a></p>
<p class="lema" data-fijo="lema"></p>
</div>
</section>

</main>
<footer class="oscuro pie" data-fijo="pie"></footer>
<div class="barra" role="region" aria-label="Your san">
<p class="barra-t" aria-hidden="true"><span class="barra-1">{%barra1%}</span><span class="barra-2">You get {%teLlegan%}</span></p>
<a href="{%urlNuevo%}" class="boton tap" data-ctx="barra">Set up your san free</a>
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
  var MESES = [tr('January'), tr('February'), tr('March'), tr('April'), tr('May'), tr('June'), tr('July'), tr('August'), tr('September'), tr('October'), tr('November'), tr('December')];
  var MESES_C = [tr('Jan'), tr('Feb'), tr('Mar'), tr('Apr'), tr('May'), tr('Jun'), tr('Jul'), tr('Aug'), tr('Sep'), tr('Oct'), tr('Nov'), tr('Dec')];
  var DIAS = [tr('Sunday'), tr('Monday'), tr('Tuesday'), tr('Wednesday'), tr('Thursday'), tr('Friday'), tr('Saturday')];
  var APP = 'https://app.misan.do/';
  function miles(n) { return n.toLocaleString('en-US'); }
  function rd(n) { return 'RD$' + miles(n); }
  function dos(n) { return (n < 10 ? '0' : '') + n; }
  function iso(d) { return d.getFullYear() + '-' + dos(d.getMonth() + 1) + '-' + dos(d.getDate()); }
  var L = document.documentElement.lang.slice(0, 2);
  /* el día en una fecha: solo el francés cambia el 1 («1er»); el inglés lleva ordinal cuando va suelto («the 15th») */
  function dia(n) { return L === 'fr' && n === 1 ? '1er' : String(n); }
  function ord(n) { return L !== 'en' ? dia(n) : n + (n > 10 && n < 14 ? 'th' : ({ 1: 'st', 2: 'nd', 3: 'rd' })[n % 10] || 'th'); }
  function largo(d) { return tr('{m} {d}, {a}', { d: dia(d.getDate()), m: MESES[d.getMonth()], a: d.getFullYear() }); }
  function corta(d) { return tr('{m} {d}', { d: dia(d.getDate()), m: MESES_C[d.getMonth()] }); }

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
    var antesTxt = antesN.length === 0 ? tr('You’re first: you get paid on the first date.')
      : tr('Before you: {q}.', { q: antesN.length === 1 ? antesN[0]
        : (antesN.length <= 3 ? tr('{a} and {b}', { a: antesN.slice(0, -1).join(', '), b: antesN[antesN.length - 1] })
          : tr('{a} and {n} more', { a: antesN.slice(0, 2).join(', '), n: antesN.length - 2 })) });

    var FREQ = { semanal: tr('Weekly'), quincenal: tr('Twice a month'), mensual: tr('Monthly') };
    var CADA = { semanal: tr('weekly'), quincenal: tr('twice a month'), mensual: tr('monthly') };
    var freqNota = '';
    if (okF) {
      var dd = diasDe(s.freq, primero);
      freqNota = s.freq === 'semanal' ? tr('Payouts are every {d}.', { d: DIAS[primero.getDay()] })
        : (s.freq === 'mensual' ? tr('Payouts are monthly, on the {d}.', { d: ord(dd[0]) })
          : tr('Payouts are twice a month, on the {d} and the {e}.', { d: ord(dd[0]), e: ord(dd[1]) }));
    }

    var notaCobro = !ok ? '' : (pct > 0
      ? tr('Your turn is worth {t}. That day you don’t pay your {c} contribution, and the {m} commission comes off.', { t: rd(turno), c: rd(c), m: rd(comFecha) })
      : tr('Your turn is worth {t}. That day you don’t pay your {c} contribution.', { t: rd(turno), c: rd(c) }));
    var notaComision = pct === 0
      ? tr('With no commission, you get back exactly what you put in: what changes is when your turn comes. If the organizer charges a commission, everyone sees it before joining.')
      : (okC ? tr('With a {p}% commission, {m} comes off every turn except the organizer’s: {m} × {n} = {t} over the whole san. Everyone sees it before joining.',
        { p: pct, m: rd(comFecha), n: n - 1, t: rd(comFecha * (n - 1)) }) : '');
    var notaTotal = !ok ? '' : tr('Over the whole san you put in {t}, in {n} contributions. The last payout is on {f}.', { t: rd(c * n), n: n, f: largo(fechas[n - 1]) });

    /* «Arma tu san gratis» abre la app con estos datos (la app rellena «Nuevo san»; si no los entiende, lo abre vacío) */
    var urlNuevo = APP + '#/nuevo' + (ok ? '?cuota=' + c + '&numeros=' + n + '&frecuencia=' + s.freq + '&primero=' + iso(primero) : '');

    var METAS = [
      [tr('Wedding'), tr('Your wedding san: you get paid on {f}.'), tr('Save for your wedding without taking out a loan.'), 'M4 14.5a5 5 0 1 0 10 0a5 5 0 1 0 -10 0 M10 14.5a5 5 0 1 0 10 0a5 5 0 1 0 -10 0 M7.2 7.5 9 5l1.8 2.5'],
      [tr('School'), tr('Your school san: you get paid on {f}.'), tr('Save for school without taking out a loan.'), 'M2 9.5 12 4.5l10 5-10 5z M6 11.5v4.5c0 1.6 2.7 3 6 3s6-1.4 6-3v-4.5 M21.5 9.7v5.3'],
      [tr('Vacation'), tr('Your vacation san: you get paid on {f}.'), tr('Save for your vacation without taking out a loan.'), 'M2.5 14.5h19l-2.6 5H5.1z M5.5 14.5v-4h13v4 M8 10.5v-3h5v3 M9.5 7.5V4.5h2v3 M8 12.5h.01 M12 12.5h.01 M16 12.5h.01'],
      [tr('Car down payment'), tr('Your car san: you get paid on {f}.'), tr('Save for your car’s down payment without taking out a loan.'), 'M5 17.5H3.5v-4.5l2-5h13l2 5v4.5H19 M9 17.5h6 M3.5 13h17 M5 17.5a2 2 0 1 0 4 0a2 2 0 1 0 -4 0 M15 17.5a2 2 0 1 0 4 0a2 2 0 1 0 -4 0'],
      [tr('Home'), tr('Your home san: you get paid on {f}.'), tr('Save for your home without taking out a loan.'), 'M3 11.5 12 4l9 7.5 M5.5 9.5V20h13V9.5 M10 20v-5.5h4V20'],
      [tr('December'), tr('Your December san: you get paid on {f}.'), tr('Get to December with your money saved up.'), 'M3.5 8.5h17v4h-17z M5 12.5V20h14v-7.5 M12 8.5V20 M12 8.5C10.5 5 7 4.5 7 6.6 7 8.2 9.5 8.5 12 8.5c2.5 0 5-.3 5-1.9 0-2.1-3.5-1.6-5 1.9'],
      [tr('Business'), tr('Your business san: you get paid on {f}.'), tr('Save for your business without taking out a loan.'), 'M4 9.5 5.5 4.5h13L20 9.5 M4 9.5a2.67 2.67 0 0 0 5.33 0 2.67 2.67 0 0 0 5.34 0 2.67 2.67 0 0 0 5.33 0 M5.5 12v8h13v-8 M10 20v-5h4v5']
    ];
    var meta = METAS[s.meta];

    var GRUPOS = [
      [tr('Money'), [
        [tr('Does MiSan hold or move the money?'), tr('No. Every payment goes straight from one person to another, as always. MiSan only keeps the record.')],
        [tr('Is MiSan a bank, a credit union or a lender?'), tr('No. MiSan only keeps the san’s records. It doesn’t lend, hold money or guarantee payments.')],
        [tr('So how do people pay?'), tr('The way you already do: transfer, cash or whatever you agree on. Whoever pays marks it and, if they have proof, can upload the photo; whoever receives it confirms it.')],
        [tr('What about the organizer’s commission?'), tr('If the organizer charges a commission (1% to 10% of each payout), everyone sees it before joining. It’s set before people join and can’t be changed afterward. The organizer doesn’t charge it on their own turn, and MiSan keeps nothing.')],
        [tr('What if someone doesn’t pay?'), tr('Everyone sees who’s up to date and who isn’t. MiSan doesn’t chase anyone or guarantee payments: only join sans with people you know.')],
        [tr('What if someone gets their payout and then stops paying?'), tr('They show as late for everyone to see, and the organizer can send them a reminder on WhatsApp. What happens next is up to the group: MiSan doesn’t collect debts.')],
        [tr('Does the proof mean the money arrived?'), tr('No. It’s a photo and it can be wrong. Whoever receives the money should check their bank before confirming.')]
      ]],
      [tr('The san'), [
        [tr('What is a san?'), tr('A group of people each put in a fixed contribution every so often and, in turns, each one gets the full amount. It’s a savings circle, also called a susu, partner or tontine.')],
        [tr('Who can set up a san?'), tr('Anyone with an account. Whoever sets it up chooses the contribution, the dates and the numbers, and invites everyone else.')],
        [tr('Can I have more than one number?'), tr('Yes. You pay and get paid for each number you have.')],
        [tr('How is it decided who goes first?'), tr('The group agrees on it. The organizer assigns the turns or draws lots.')],
        [tr('Can I bring my san over from Excel or a notebook?'), tr('Yes, even if it’s already started. You can upload your Excel list or type it in when you set up the san.')],
        [tr('Do the dates have to be regular?'), tr('No. They can be weekly, twice a month, monthly or whatever the group agrees on.')]
      ]],
      [tr('Your account'), [
        [tr('How do I sign in?'), tr('With your email. You get a 6-digit code; there are no passwords to remember.')],
        [tr('Do my people have to download something or create an account?'), tr('There’s nothing to download: they join with the link you send them, from their phone’s browser. The first time, they enter their email and the code they receive.')],
        [tr('Who sees my data?'), tr('The people in your san see your name, your turn and whether your payments are sent or confirmed. Your payout account is seen by whoever has to pay you. Your email isn’t shown.')],
        [tr('Do you sell my data?'), tr('No. It’s used only to make the san work, and an encrypted backup is saved every night.')],
        [tr('Can I delete my account?'), tr('Yes, from your profile, when you have no sans under way and no open payments.')],
        [tr('Does it work offline?'), tr('It needs internet to save payments.')],
        [tr('What do I do if something doesn’t add up?'), tr('In the app you’ll find “Report a problem”. You can also write to soporte@misan.do.')],
        [tr('How do I contact you?'), tr('For questions or business proposals, write to info@misan.do.')],
        [tr('Do I have to be an adult?'), tr('Yes, 18 or older.')]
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
      resumen: tr('Example: {n} numbers at {c} each, {cada}', { n: n, c: okC ? rd(c) : 'RD$—', cada: CADA[s.freq] }),
      colsCel: n <= 5 ? n : (n <= 10 ? Math.ceil(n / 2) : 5),
      colsPc: n <= 10 ? n : Math.ceil(n / 2),
      turnos: turnos,
      antesTxt: antesTxt,
      resL: tr('Your turn is {k} of {n}. You get paid on', { k: k, n: n }),
      fechaCobro: ok ? largo(fechas[k - 1]) : '—',
      teLleganN: ok ? miles(llegan) : '—',
      teLlegan: ok ? rd(llegan) : '—',
      notaCobro: notaCobro,
      urlNuevo: urlNuevo,
      barra1: tr('Turn {n}', { n: dos(k) }) + (ok ? ' · ' + tr('{f}, {a}', { f: corta(fechas[k - 1]), a: fechas[k - 1].getFullYear() }) : ''),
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
      otroMsg: enOtro && !okC ? tr('Enter the contribution per number, in pesos (from 1 to 9,999,999).') : '',
      cambiaOtro: function (ev) { setState({ otro: ev && ev.target ? ev.target.value : '', modo: 'otro' }); },
      freqs: ['semanal', 'quincenal', 'mensual'].map(function (f) {
        return { label: FREQ[f], pressed: String(s.freq === f), pick: function () { setState({ freq: f }); } };
      }),
      freqNota: freqNota,
      inicio: PRE ? '' : iso(primero),
      hoyIso: PRE ? null : iso(hoy),
      fechaMal: String(pasada && !PRE),
      fechaMsg: pasada && !PRE ? tr('That date has passed. Set the first payout for today or later.') : '',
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
      cierreTxt: ok ? meta[1].replace('{f}', largo(fechas[k - 1])) : tr('The numbers, in plain sight of everyone.'),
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
    v.setAttribute('aria-label', tr('Video in Spanish: {t}', { t: t }));
    b.setAttribute('aria-label', tr('Play: {t}', { t: t }));
    if (reproducir) {
      if (!pc.matches && escena.scrollIntoView) escena.scrollIntoView({ block: 'center', behavior: quieto ? 'auto' : 'smooth' });
      tocar();
    }
  }
  /* el peso del vídeo completo, según el que se va a ver aquí */
  items.forEach(function (it) {
    var peso = it.querySelector('.vd-peso');
    if (peso && it.getAttribute('data-mb-h') && pc.matches) peso.textContent = tr('{n} MB', { n: it.getAttribute('data-mb-h') });
    it.addEventListener('click', function () { pon(it, true); });
  });
  b.addEventListener('click', tocar);
  if (err) err.addEventListener('click', tocar);
  v.addEventListener('error', function () { aviso(true); });
  v.addEventListener('play', function () { b.hidden = true; aviso(false); });
  v.addEventListener('ended', function () { b.hidden = false; });
  if (items.length) pon(items[0], false);
})();
