/* Generado por portada/traducir.py desde el archivo en español: no se edita a mano. */
(function () {
  'use strict';
  var app = document.getElementById('app');
  /* La plantilla con la que se repinta #app: solo lo que cambia. Lo que va con data-fijo está escrito una sola vez, en la
     página, y aquí es un elemento vacío que el motor no toca. */
  var TPL = /*html*/`
<div class="pagina">
<header data-fijo="cabecera"></header>
<main>

<!-- a) Inicio: la oferta y el taco del almanaque; tu fecha es la hoja de hoy -->
<section id="inicio" class="naranja">
<div class="w hero">
<div data-fijo="oferta"></div>
<div class="taco" id="calcula">
<div class="lomo"><p>{%resumen%}</p><a href="#datos">Change</a></div>
<div class="talones rasgado" aria-hidden="true"><sc-for list="{%talones%}" as="x"><i></i></sc-for></div>
<div class="hoja">
<div class="hoja-dia">
<div class="dia">
<p class="j-d" aria-hidden="true">{%diaCobro%}</p>
<div aria-live="polite">
<p class="res-l">{%resL%}</p>
<p class="res-fecha">{%fechaCobro%}</p>
<p class="res-llegan" data-ctx="hoja">You get {%teLlegan%}</p>
</div>
</div>
<div class="vuela" data-fijo="vuela" aria-hidden="true"></div>
</div>
<h2 class="toca" id="lbl-turno">Tap your turn</h2>
<div class="ronda" role="group" aria-labelledby="lbl-turno" style="--cols-cel: {%colsCel%}; --cols-pc: {%colsPc%}">
<sc-for list="{%turnos%}" as="t">
<button type="button" class="puesto {%t.cls%}" onClick="{%t.pick%}" aria-pressed="{%t.pressed%}"><span class="oculto">Turn </span><span class="p-num">{%t.num%}</span><span class="oculto">{%t.quien%}</span><span class="p-fecha">{%t.fecha%}</span></button>
</sc-for>
</div>
</div>
<div class="quedan" aria-hidden="true"><sc-for list="{%quedan%}" as="x"><i></i></sc-for></div>
</div>
<div class="accion">
<a href="{%urlNuevo%}" class="boton" data-cta>Set up your san free</a>
<p class="micro">Sign in with your email · no password · no card</p>
</div>
</div>
<div data-fijo="franja"></div>
</section>
<link data-fijo="hoja">
<link data-fijo="hoja">

<!-- b) La calculadora y los meses del san -->
<section id="datos" class="datos">
<div class="w">
<h2>Change your san’s details</h2>
<p class="datos-p">This is an example: in your san, you all agree on the contribution and the dates.</p>
<div class="ctrls">
<div class="ctrl ctrl-fila c-num">
<span class="ctrl-l" id="lbl-numeros">Numbers<span class="ctrl-n">One per date</span></span>
<div class="paso" role="group" aria-labelledby="lbl-numeros">
<button type="button" onClick="{%menos%}" disabled="{%menosOff%}" aria-label="One number fewer"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" stroke="currentColor" stroke-width="4"><path d="M2 9h14"/></svg></button>
<output aria-live="polite">{%numeros%}</output>
<button type="button" class="mas" onClick="{%mas%}" disabled="{%masOff%}" aria-label="One number more"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" stroke="currentColor" stroke-width="4"><path d="M2 9h14M9 2v14"/></svg></button>
</div>
</div>
<div class="ctrl c-cuota">
<span class="ctrl-l" id="lbl-cuota">Contribution per number</span>
<div class="chips" role="group" aria-labelledby="lbl-cuota">
<sc-for list="{%cuotas%}" as="c">
<button type="button" class="chip" onClick="{%c.pick%}" aria-pressed="{%c.pressed%}">{%c.label%}</button>
</sc-for>
<label class="otro" data-estado="{%otroEstado%}"><span aria-hidden="true">RD$</span><input id="otro-monto" type="text" inputmode="numeric" autocomplete="off" maxlength="12" placeholder="Other amount" aria-label="Other amount, in pesos" aria-describedby="otro-msg" aria-invalid="{%otroMal%}" value="{%otroTxt%}" onChange="{%cambiaOtro%}"></label>
</div>
<p id="otro-msg" class="msg" aria-live="polite">{%otroMsg%}</p>
</div>
<div class="ctrl c-freq">
<span class="ctrl-l" id="lbl-freq">How often</span>
<div class="chips chips-3" role="group" aria-labelledby="lbl-freq">
<sc-for list="{%freqs%}" as="q">
<button type="button" class="chip" onClick="{%q.pick%}" aria-pressed="{%q.pressed%}">{%q.label%}</button>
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
<button type="button" onClick="{%comMenos%}" disabled="{%comMenosOff%}" aria-label="Lower commission"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" stroke="currentColor" stroke-width="4"><path d="M2 9h14"/></svg></button>
<output aria-live="polite">{%comision%}%</output>
<button type="button" class="mas" onClick="{%comMas%}" disabled="{%comMasOff%}" aria-label="Higher commission"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" stroke="currentColor" stroke-width="4"><path d="M2 9h14M9 2v14"/></svg></button>
</div>
</div>
</div>
<div class="meses" style="--cm: {%colsMes%}">
<sc-for list="{%meses%}" as="m"><div class="mes" aria-hidden="true"><p class="mes-n">{%m.nombre%}</p><div class="dias"><sc-for list="{%m.dias%}" as="d"><i class="{%d.c%}">{%d.n%}</i></sc-for></div></div></sc-for>
<p class="{%antesCls%}">{%antesTxt%}</p>
<sc-if value="{%hayMas%}"><button type="button" class="enl ver-m" onClick="{%verMeses%}" aria-expanded="{%todos%}">{%verTxt%}</button></sc-if>
</div>
<div class="notas">
<p>{%notaCobro%} {%notaTotal%}</p>
<p>{%notaComision%}</p>
</div>
</div>
</section>

<!-- c) Metas -->
<section id="metas" class="metas">
<div class="w">
<h2>What’s your san for?</h2>
<div class="metas-chips" role="group" aria-label="Choose your goal">
<sc-for list="{%metas%}" as="g">
<button type="button" class="meta" onClick="{%g.pick%}" aria-pressed="{%g.pressed%}">{%g.label%}</button>
</sc-for>
</div>
<p class="meta-frase" aria-live="polite">{%fraseMetaA%} <span class="con-misan">With MiSan.</span></p>
<a href="#como-funciona" class="enl">See how it works</a>
</div>
</section>

<!-- d) Cómo funciona: tres pasos y los vídeos -->
<section data-fijo="como"></section>

<!-- e) Lo que MiSan hace por tu san -->
<section data-fijo="hace"></section>

<!-- f) Lo que MiSan es y lo que no es (confianza y reglas, juntas) -->
<section data-fijo="confianza"></section>

<!-- g) ¿Para quién es? -->
<section data-fijo="quien"></section>

<!-- h) Planes -->
<section id="planes" class="planes">
<div class="w">
<div class="hoy">
<div class="talones rasgado" aria-hidden="true"><i></i><i></i><i></i></div>
<h2>Today, MiSan is free.</h2>
<div>
<h3>Now: free, no card.</h3>
<p>Set up your san, invite people and keep track.</p>
<a href="{%urlNuevo%}" class="boton" data-cta>Set up your san free</a>
</div>
</div>
<div class="deb">
<h3>Later on</h3>
<p>There will be plans for people who run several sans or do it for a living. Your first san will still be free.</p>
</div>
<div class="finos" aria-hidden="true"><i></i><i></i><i></i></div>
<ul data-fijo="promesas"></ul>
</div>
</section>

<!-- i) Preguntas -->
<section data-fijo="preguntas"></section>

<!-- j) Cierre: lo que salió de tu visita y el botón -->
<section id="cierre" class="naranja cierre rasgado">
<div class="w">
<p class="cierre-t">{%cierreTxt%}</p>
<div class="fin">
<a href="{%urlNuevo%}" class="boton boton-claro" data-cta>Set up your san free</a>
<p class="micro">Sign in with your email · no password · no card</p>
<p class="ya">Already have an account? <a href="https://app.misan.do/">Sign in</a></p>
</div>
<p data-fijo="lema"></p>
</div>
</section>

</main>
<footer data-fijo="pie"></footer>
<div class="barra" role="region" aria-label="Your san">
<p class="barra-t" aria-hidden="true"><span class="barra-1">{%barra1%}</span><span class="barra-2">You get {%teLlegan%}</span></p>
<a href="{%urlNuevo%}" class="boton" data-ctx="barra">Set up your san free</a>
</div>
</div>
`;
  /* PRE: solo cuando se regenera #app desde la plantilla (probar_idiomas.py --repintar). Es lo que se ve sin JavaScript: el
     ejemplo va del 15 de enero al 30 de mayo, sin año, día de la semana ni meses, y el enlace a la app sin datos. Así no
     queda una fecha vieja escrita: las de verdad se calculan al abrir. */
  var PRE = window.__MISAN_PRE__ === true;

  /* ---------- estado ---------- */
  var state = { meta: 0, numeros: 10, cuota: 1000, modo: 'atajo', otro: '', freq: 'quincenal', miTurno: 7, inicio: '', comision: 0, todos: false };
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
  /* la de la hoja: con el día de la semana, y con el año solo si falta casi un año (para que no se confunda con el de ahora) */
  function deHoja(d, hoy) {
    if (PRE) return tr('{m} {d}', { d: dia(d.getDate()), m: MESES[d.getMonth()] });
    var lejos = d - hoy > 330 * 864e5;
    var f = lejos ? largo(d) : tr('{m} {d}', { d: dia(d.getDate()), m: MESES[d.getMonth()] });
    return tr('{s}, {f}', { s: DIAS[d.getDay()], f: lejos ? f : f.replace(/ /g, '\u00a0') });
  }
  function mayus(t) { return t.charAt(0).toUpperCase() + t.slice(1); }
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
    if (PRE) primero = new Date(2027, 0, 15);
    var pasada = !PRE && primero < hoy;
    var okF = !pasada;
    var fechas = okF ? fechasDePago(s.freq, primero, n) : [];

    /* las cuentas al cobrar, como la app (ResultadoCalculadora): tu turno, menos tu cuota y, si hay, la comisión */
    var turno = okC ? c * n : 0;
    var comFecha = okC ? Math.floor(turno * pct / 100) : 0;
    var llegan = okC ? turno - c - (pct > 0 ? comFecha : 0) : 0;
    var ok = okC && okF, viva = ok && !PRE;

    var turnos = [], colsCel = n <= 5 ? n : 5, colsPc = n <= 10 ? n : Math.ceil(n / 2);
    for (var i = 1; i <= n; i++) {
      var mio = i === k, nombre = NOMBRES[i - 1];
      var f = fechas[i - 1];
      turnos.push({
        num: i, pressed: String(mio),
        fecha: f ? corta(f) : '',
        cls: (i < k ? 'antes' : (mio ? 'tu' : 'despues')) + (i % colsCel === 0 ? ' fin-cel' : '') + (i % colsPc === 0 ? ' fin-pc' : ''),
        quien: mio ? ', ' + tr('You') + ', ' : ', ' + nombre + (f ? ', ' : ''),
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
    var notaTotal = !viva ? '' : tr('Over the whole san you put in {t}, in {n} contributions. The last payout is on {f}.', { t: rd(c * n), n: n, f: largo(fechas[n - 1]) });

    /* «Arma tu san gratis» abre la app con estos datos (la app rellena «Nuevo san»; si no los entiende, lo abre vacío) */
    var urlNuevo = APP + '#/nuevo' + (viva ? '?cuota=' + c + '&numeros=' + n + '&frecuencia=' + s.freq + '&primero=' + iso(primero) : '');

    var METAS = [
      [tr('Wedding'), tr('Your wedding san: you get paid on {f}.'), tr('Save for your wedding without taking out a loan.')],
      [tr('School'), tr('Your school san: you get paid on {f}.'), tr('Save for school without taking out a loan.')],
      [tr('Vacation'), tr('Your vacation san: you get paid on {f}.'), tr('Save for your vacation without taking out a loan.')],
      [tr('Car down payment'), tr('Your car san: you get paid on {f}.'), tr('Save for your car’s down payment without taking out a loan.')],
      [tr('Home'), tr('Your home san: you get paid on {f}.'), tr('Save for your home without taking out a loan.')],
      [tr('December'), tr('Your December san: you get paid on {f}.'), tr('Get to December with your money saved up.')],
      [tr('Business'), tr('Your business san: you get paid on {f}.'), tr('Save for your business without taking out a loan.')]
    ];
    var meta = METAS[s.meta];

    /* los meses del san: los días de cobro, marcados. Con más de seis se ven seis (con el tuyo dentro) y un botón para verlos todos. */
    var meses = [], miMes = 0, desde, total, TOPE = 6;
    if (okF && !PRE) {
      fechas.forEach(function (f, i) {
        var u = meses[meses.length - 1];
        while (!u || u.y !== f.getFullYear() || u.m !== f.getMonth()) {
          var p = u ? new Date(u.y, u.m + 1, 1) : new Date(f.getFullYear(), f.getMonth(), 1);
          u = { y: p.getFullYear(), m: p.getMonth(), cobros: {} };
          meses.push(u);
        }
        u.cobros[f.getDate()] = i + 1;
        if (i + 1 === k) miMes = meses.length - 1;
      });
    }
    total = meses.length;
    desde = Math.max(0, Math.min(miMes - 2, total - TOPE));
    if (!s.todos && total > TOPE) meses = meses.slice(desde, desde + TOPE);
    meses = meses.map(function (u, i) {
      var dias = DIAS.map(function (d) { return { c: 's', n: d.charAt(0).toUpperCase() }; }), j, x;
      for (j = new Date(u.y, u.m, 1).getDay(); j > 0; j--) dias.push({ c: '', n: '' });
      for (j = 1, x = new Date(u.y, u.m + 1, 0).getDate(); j <= x; j++) {
        var c2 = u.cobros[j];
        dias.push({ c: c2 ? 'c ' + (c2 < k ? 'antes' : (c2 === k ? 'tu' : 'despues')) : '', n: j });
      }
      return { nombre: mayus(MESES[u.m]) + (u.y !== hoy.getFullYear() && (u.m === 0 || i === 0) && fechas[n - 1].getFullYear() !== fechas[0].getFullYear() ? ' ' + u.y : ''), dias: dias };
    });
    function veces(x) { var r = []; while (r.length < x) r.push(1); return r; }

    return {
      resumen: tr('Example: {n} numbers at {c} each, {cada}', { n: n, c: okC ? rd(c) : 'RD$—', cada: CADA[s.freq] }),
      colsCel: colsCel,
      colsPc: colsPc,
      talones: veces(Math.min(k - 1, 6)),
      quedan: veces(Math.min(n - k, 4)),
      diaCobro: ok ? fechas[k - 1].getDate() : '—',
      meses: meses,
      colsMes: meses.length === 6 || meses.length > 10 ? 6 : 5,
      hayMas: total > TOPE,
      todos: String(s.todos),
      verTxt: s.todos ? tr('Show fewer months') : tr('Show all {n} months', { n: total }),
      verMeses: function () { setState({ todos: !s.todos }); },
      antesCls: 'antes-que' + (meses.length % 2 ? '' : ' fila'),
      turnos: turnos,
      antesTxt: antesTxt,
      resL: tr('Your turn is {k} of {n}. You get paid on', { k: k, n: n }),
      fechaCobro: ok ? deHoja(fechas[k - 1], hoy) : '—',
      teLlegan: ok ? rd(llegan) : '—',
      notaCobro: notaCobro,
      urlNuevo: urlNuevo,
      barra1: tr('Turn {n}', { n: dos(k) }) + (viva ? ' · ' + tr('{f}, {a}', { f: corta(fechas[k - 1]), a: fechas[k - 1].getFullYear() }) : ''),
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
      fechaMal: String(pasada),
      fechaMsg: pasada ? tr('That date has passed. Set the first payout for today or later.') : '',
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
        return { label: mm[0], pressed: String(s.meta === i), pick: function () { setState({ meta: i }); } };
      }),
      fraseMetaA: meta[2],
      cierreTxt: viva ? meta[1].replace('{f}', largo(fechas[k - 1])) : tr('The numbers, in plain sight of everyone.')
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
  function repinta() {
    handlers = [];
    tpl.innerHTML = out(AST, renderVals());
    var nuevo = tpl.content;
    var ac = app.childNodes, bc = nuevo.childNodes, i;
    for (i = 0; i < bc.length; i++) { if (i < ac.length) sync(ac[i], bc[i]); else app.appendChild(bc[i].cloneNode(true)); }
    while (ac.length > bc.length) app.removeChild(app.lastChild);
  }


  /* ---------- el almanaque: la hoja vieja se arranca y cae; debajo ya está la nueva ---------- */
  var quieto = PRE || !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
  var vuela = app.querySelector('.vuela');
  function hojaDeHoy() { return app.querySelector('.dia'); }
  function suelta(hoja, espera) {
    var d = document.createElement('div');
    [].forEach.call(hoja.querySelectorAll('[aria-live]'), function (e) { e.removeAttribute('aria-live'); });
    d.appendChild(hoja);
    vuela.insertBefore(d, vuela.firstChild);
    d.animate([
      { transform: 'none', opacity: 1 },
      { transform: 'translateY(4%) rotate(-3deg)', opacity: 1, offset: .4 },
      { transform: 'translate(-3%,34%) rotate(-8deg)', opacity: 1, offset: .75 },
      { transform: 'translate(-5%,62%) rotate(-12deg)', opacity: 0 }
    ], { duration: 380, delay: espera, easing: 'ease-in', fill: 'both' }).onfinish = function () { d.remove(); };
  }
  function puede() {
    if (quieto || !vuela || !vuela.animate) return false;
    var r = vuela.getBoundingClientRect();
    return r.bottom > 0 && r.top < window.innerHeight;
  }
  function render() {
    var antes = hojaDeHoy(), copia = antes.cloneNode(true), n = antes.querySelector('.res-fecha').textContent;
    repinta();
    if (puede() && hojaDeHoy().querySelector('.res-fecha').textContent !== n) {
      while (vuela.lastChild) vuela.removeChild(vuela.lastChild); /* si se toca rápido, cae solo la última */
      suelta(copia, 0);
    }
  }
  /* Al abrir, una sola vez y en un segundo: pasan los días de los turnos de antes hasta llegar al tuyo. Solo cambia el número: lo
     que se lee (tu fecha y lo que te llega) está desde el principio en todas las hojas. */
  function abre() {
    repinta();
    if (!puede()) return;
    var p = app.querySelectorAll('.puesto'), k = [].findIndex.call(p, function (e) { return e.getAttribute('aria-pressed') === 'true'; });
    for (var i = Math.max(0, k - 4), v = 0; i < k; i++, v++) {
      var h = hojaDeHoy().cloneNode(true), f = p[i].querySelector('.p-fecha').textContent;
      h.querySelector('.j-d').textContent = f.replace(/\D/g, '');
      suelta(h, 200 + v * 170);
    }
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
  abre();
})();

/* Celular: la barra de abajo («Arma tu san gratis», con tu turno y lo que te llega) aparece cuando no se ve ningún
   otro botón para armar el san, y se esconde cuando hay uno en pantalla. */
(function () {
  'use strict';
  var d = document.documentElement;
  if (window.__MISAN_PRE__ || !('IntersectionObserver' in window)) return;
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

/* Preguntas: están todas escritas en la página (y sin JavaScript se ven todas); aquí solo se cambia de tema. */
(function () {
  'use strict';
  var temas = [].slice.call(document.querySelectorAll('.tema')), grupos = document.querySelectorAll('.faq-g');
  temas.forEach(function (b, i) {
    b.addEventListener('click', function () {
      temas.forEach(function (x, n) {
        x.setAttribute('aria-pressed', String(n === i));
        grupos[n].classList.toggle('ve', n === i);
      });
      [].forEach.call(document.querySelectorAll('.faq'), function (f) { f.open = false; });
      grupos[i].querySelector('.faq').open = true;
    });
  });
  /* el desplegable de idioma se cierra al tocar fuera o con Escape */
  var idi = document.querySelector('details.idi');
  if (!idi) return;
  document.addEventListener('click', function (ev) { if (!idi.contains(ev.target)) idi.open = false; });
  idi.addEventListener('keydown', function (ev) { if (ev.key === 'Escape' && idi.open) { idi.open = false; idi.querySelector('summary').focus(); } });
})();

/* Vídeos de «Cómo funciona»: en computadora sale el horizontal si lo hay; en celular, el vertical. Nada se descarga
   hasta tocar. Si un vídeo no carga, se dice y se puede intentar otra vez. */
(function () {
  'use strict';
  var v = document.getElementById('vd-video'), b = document.getElementById('vd-play'), err = document.getElementById('vd-error');
  if (!v || !b || window.__MISAN_PRE__) return;
  var escena = v.parentNode;
  var items = [].slice.call(document.querySelectorAll('.vd-item'));
  var pc = window.matchMedia ? matchMedia('(min-width:68.75em)') : { matches: false };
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
