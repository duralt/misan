/* Back office de MiSan. Sin framework. Todo dato se pinta con textContent / nodos de texto. */
(function () {
  'use strict';

  var SECCIONES = [
    { id: 'resumen', titulo: 'Resumen' },
    { id: 'personas', titulo: 'Personas y sanes' },
    { id: 'avisos', titulo: 'Avisos' },
    { id: 'reportes', titulo: 'Reportes' },
    { id: 'bitacora', titulo: 'Bitácora y versiones' },
    { id: 'accesos', titulo: 'Quién entra' }
  ];
  var NOMBRE_SECCION = { resumen: 'Resumen', personas: 'Personas', avisos: 'Avisos', reportes: 'Reportes', bitacora: 'Bitácora', accesos: 'Accesos' };
  var NIVELES = { 0: 'Sin acceso', 1: 'Solo vista', 2: 'Control' };
  var ROLES = {
    dueno: { n: 'Dueño', p: { resumen: 2, personas: 2, avisos: 2, reportes: 2, bitacora: 2, accesos: 2 } },
    administrador: { n: 'Administrador', p: { resumen: 2, personas: 2, avisos: 2, reportes: 2, bitacora: 1, accesos: 0 } },
    soporte: { n: 'Soporte', p: { resumen: 1, personas: 1, avisos: 0, reportes: 2, bitacora: 0, accesos: 0 } },
    vista: { n: 'Solo vista', p: { resumen: 1, personas: 1, avisos: 1, reportes: 1, bitacora: 1, accesos: 0 } },
    a_medida: { n: 'A la medida', p: null }
  };
  var ESTADOS_REPORTE = [['abierto', 'Abierto'], ['visto', 'Visto'], ['resuelto', 'Resuelto']];
  var PIEZAS = { app: 'App', portada: 'Portada', admin: 'Back office', base: 'Base de datos', avisos: 'Avisos' };
  var SUBTITULOS = {
    personas: 'Quién usa MiSan y en qué sanes está.',
    avisos: 'Lo que MiSan le manda a la gente, canal por canal.',
    reportes: 'Lo que la gente escribe desde «Reportar un problema» y los errores que manda la app.',
    bitacora: 'Quién hizo qué en este panel, y qué está publicado.',
    accesos: 'Quién puede entrar a este panel y qué puede hacer en cada sección.'
  };
  /* Estados de san: [en plural para el resumen, en singular para una píldora, tono] */
  var ESTADOS_SAN = {
    activo: ['En marcha', 'En marcha', 'tinta'], formando: ['Se están armando', 'Se está armando', 'oro'],
    en_formacion: ['Se están armando', 'Se está armando', 'oro'], terminado: ['Terminados', 'Terminado', 'neutro'],
    cerrado: ['Cerrados', 'Cerrado', 'neutro'], cancelado: ['Cancelados', 'Cancelado', 'rojo']
  };
  var ACCIONES = {
    ver_persona: 'Vio la ficha de una persona', ver_san: 'Vio la ficha de un san', san_plus: 'Cambió el Plus de un san',
    reporte_marcar: 'Marcó un reporte', acceso_poner: 'Dio o cambió un acceso', acceso_quitar: 'Quitó un acceso'
  };
  var MENSAJES = {
    sin_acceso: 'No tienes permiso para esto. Pídele a quien maneja los accesos que te lo dé.',
    falta_segundo_paso: 'Falta el segundo paso. Confirma con el código de tu aplicación.',
    no_encontrado: 'Eso ya no existe. Puede que alguien lo haya quitado.',
    ultimo_dueno: 'No se puede: tiene que quedar al menos un dueño.',
    rol_invalido: 'Ese rol no es válido. Elige uno de la lista.',
    sesion: 'Tu sesión venció. Entra de nuevo.',
    dato_invalido: 'Ese valor no sirve.',
    otro: 'No se pudo completar. Intenta de nuevo en un momento.'
  };
  var INACTIVIDAD_MS = 30 * 60 * 1000;
  var MARCA = 'misan_admin_actividad';
  var MSG_INACTIVO = 'Cerramos tu sesión porque pasaron 30 minutos sin usar el panel.';
  var ultimaMarca = 0;

  var sb = null;
  var cfg = { entorno: 'pruebas', anon: '' };
  var yo = null;
  var gen = 0;
  var tIdle = null;
  var tAviso = null;
  var $ = function (id) { return document.getElementById(id); };

  /* ---------- Ayudas ---------- */
  function h(tag, props) {
    var e = document.createElement(tag);
    if (props) {
      Object.keys(props).forEach(function (k) {
        var v = props[k];
        if (v === null || v === undefined || v === false || k === 'style') { return; }
        if (k === 'class') { e.className = v; }
        else if (k === 'text') { e.textContent = String(v); }
        else if (k === 'on') { Object.keys(v).forEach(function (ev) { e.addEventListener(ev, v[ev]); }); }
        else { e.setAttribute(k, v === true ? '' : String(v)); }
      });
    }
    for (var i = 2; i < arguments.length; i++) { agregar(e, arguments[i]); }
    return e;
  }
  function agregar(e, c) {
    if (c === null || c === undefined || c === false) { return; }
    if (Array.isArray(c)) { c.forEach(function (x) { agregar(e, x); }); return; }
    e.appendChild(c.nodeType ? c : document.createTextNode(String(c)));
  }
  function vaciar(e) { while (e.firstChild) { e.removeChild(e.firstChild); } return e; }
  function fecha(iso, conHora) {
    if (!iso) { return '—'; }
    var d = new Date(iso);
    if (isNaN(d)) { return '—'; }
    var o = { day: 'numeric', month: 'short', year: 'numeric' };
    if (conHora) { o.hour = 'numeric'; o.minute = '2-digit'; }
    return d.toLocaleString('es-DO', o).replace(/ de (\d{4})/, ' $1');
  }
  function fechaDia(s) {
    if (!s) { return '—'; }
    var p = String(s).slice(0, 10).split('-');
    if (p.length !== 3) { return String(s); }
    return new Date(+p[0], +p[1] - 1, +p[2]).toLocaleDateString('es-DO', { day: 'numeric', month: 'short', year: 'numeric' }).replace(/ de (\d{4})/, ' $1');
  }
  function num(n) { return (n === null || n === undefined) ? '—' : Number(n).toLocaleString('es-DO'); }
  function dinero(n) { return (n === null || n === undefined) ? '—' : 'RD$ ' + Number(n).toLocaleString('es-DO'); }
  function bonito(t) { t = String(t == null ? '' : t).replace(/_/g, ' '); return t.charAt(0).toUpperCase() + t.slice(1); }
  function etiqueta(texto, tono) { return h('span', { class: 'etiqueta et-' + (tono || 'neutro'), text: texto }); }
  function iniciales(nombre) {
    var p = String(nombre || '').trim().split(/\s+/).filter(Boolean);
    return ((p[0] || '?').charAt(0) + (p.length > 1 ? p[1].charAt(0) : '')).toUpperCase();
  }
  function mismoDia(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
  function diaCorto(iso) {
    var d = new Date(iso);
    return isNaN(d) ? '—' : d.toLocaleDateString('es-DO', { day: 'numeric', month: 'short' }).replace(/\.$/, '');
  }
  function hora(iso) {
    var d = new Date(iso);
    return isNaN(d) ? '' : d.toLocaleTimeString('es-DO', { hour: 'numeric', minute: '2-digit' });
  }
  /* «hoy, 8:20 p. m.», «ayer, 9:05 a. m.» o «14 dic, 9:05 a. m.» */
  function cuando(iso) {
    if (!iso) { return '—'; }
    var d = new Date(iso);
    if (isNaN(d)) { return '—'; }
    var hoy = new Date(), ayer = new Date(); ayer.setDate(hoy.getDate() - 1);
    var dia = mismoDia(d, hoy) ? 'hoy' : (mismoDia(d, ayer) ? 'ayer' : diaCorto(iso));
    return dia + ', ' + hora(iso);
  }
  function hoyLargo() {
    var t = new Date().toLocaleDateString('es-DO', { weekday: 'long', day: 'numeric', month: 'long' }).replace(',', '');
    return t.charAt(0).toUpperCase() + t.slice(1);
  }
  function estadoSan(e, plural) {
    var x = ESTADOS_SAN[e];
    return x ? { texto: plural ? x[0] : x[1], tono: x[2] } : { texto: bonito(e), tono: tonoEstadoSan(e) };
  }
  function pildoraSan(e) { var x = estadoSan(e, false); return etiqueta(x.texto, x.tono); }

  /* ---------- Iconos y logo (trazos de docs/maquetas/back-office/maqueta.html) ---------- */
  /* El espacio de nombres SVG lo da el propio navegador: así no hay direcciones escritas en el código. */
  var NS_SVG = new DOMParser().parseFromString('<svg></svg>', 'text/html').body.firstChild.namespaceURI;
  function svgEl(tag, atr) {
    var e = document.createElementNS(NS_SVG, tag);
    Object.keys(atr || {}).forEach(function (k) { e.setAttribute(k, String(atr[k])); });
    return e;
  }
  function R(x, y, w, alto, rx) { return ['rect', { x: x, y: y, width: w, height: alto, rx: rx }]; }
  function P(d) { return ['path', { d: d }]; }
  function C(cx, cy, r) { return ['circle', { cx: cx, cy: cy, r: r }]; }
  var ICONOS = {
    resumen: [R(4, 4, 7, 9, 1.8), R(13, 4, 7, 5, 1.8), R(13, 11, 7, 9, 1.8), R(4, 15, 7, 5, 1.8)],
    personas: [C(9, 9, 3.2), C(16.5, 10, 2.6), P('M3.5 19c.6-3.2 2.8-5 5.5-5s4.9 1.8 5.5 5'), P('M14.6 14.6c.6-.3 1.2-.4 1.9-.4 2.2 0 3.8 1.5 4.2 4.3')],
    avisos: [P('M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 1.5h-15z'), P('M10 20.5a2.2 2.2 0 0 0 4 0')],
    reportes: [P('M5 5.5h14a1.5 1.5 0 0 1 1.5 1.5v8.5a1.5 1.5 0 0 1-1.5 1.5h-7.5L7 20.5V17H5a1.5 1.5 0 0 1-1.5-1.5V7A1.5 1.5 0 0 1 5 5.5z'), P('M8 10h8M8 13h5')],
    bitacora: [P('M6 4.5h12v15H6z'), P('M9 8.5h6M9 12h6M9 15.5h3.5')],
    accesos: [R(5.5, 10.5, 13, 9.5, 2), P('M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5')],
    salir: [P('M10 4.5H6A1.5 1.5 0 0 0 4.5 6v12A1.5 1.5 0 0 0 6 19.5h4'), P('M14.5 8 18.5 12l-4 4M18.5 12H9.5')],
    servidor: [R(4, 5, 16, 6, 1.8), R(4, 13, 16, 6, 1.8), P('M7.5 8h.01M7.5 16h.01')],
    pagos: [P('M6.5 3.5h8l3.5 3.5v13.5h-11.5z'), P('M14.5 3.5V7H18M9.5 12h5M9.5 15.5h5')],
    pausa: [R(7, 5.5, 3.4, 13, 1), R(13.6, 5.5, 3.4, 13, 1)],
    seguir: [P('M8 5.5v13l10.5-6.5z')],
    whatsapp: [P('M4.5 19.5 5.6 16A7.5 7.5 0 1 1 8.4 18.6z')],
    correo: [R(3.5, 6, 17, 12.5, 2), P('m4 7 8 6 8-6')],
    telefono: [R(7, 3.5, 10, 17, 2.2), P('M10.5 17.5h3')],
    persona: [C(12, 8.5, 3.8), P('M4.5 20c.8-4 3.8-6 7.5-6s6.7 2 7.5 6')],
    adelante: [P('M9.5 5.5 16 12l-6.5 6.5')],
    atras: [P('M14.5 5.5 8 12l6.5 6.5')],
    buscar: [C(11, 11, 6), P('m20 20-4.6-4.6')],
    listo: [P('m5 12.5 4.5 4.5L19 7.5')]
  };
  function icono(nombre, tam) {
    var t = tam || 22;
    var g = svgEl('svg', { class: 'icono', width: t, height: t, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.8,
      'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': 'true', focusable: 'false' });
    (ICONOS[nombre] || []).forEach(function (p) { g.appendChild(svgEl(p[0], p[1])); });
    return g;
  }
  /* La marca: cuadro rojo con los puntos del san (el primero en oro). */
  function logoMarca() {
    var g = svgEl('svg', { class: 'icono', width: 36, height: 36, viewBox: '0 0 64 64', 'aria-hidden': 'true', focusable: 'false' });
    g.appendChild(svgEl('rect', { x: 0, y: 0, width: 64, height: 64, rx: 15, fill: '#A8341F' }));
    g.appendChild(svgEl('rect', { x: 40.94, y: 14.06, width: 9, height: 9, rx: 2, fill: '#F7F2EE' }));
    [[47.4, 28.4], [41.84, 41.84], [28.4, 47.4], [14.96, 41.84], [9.4, 28.4], [14.96, 14.96]].forEach(function (p) {
      g.appendChild(svgEl('rect', { x: p[0], y: p[1], width: 7.2, height: 7.2, rx: 1.6, fill: 'none', stroke: '#F7F2EE', 'stroke-width': 1.8 }));
    });
    g.appendChild(svgEl('rect', { x: 27.5, y: 8.5, width: 9, height: 9, rx: 2, fill: '#F2B33D' }));
    return g;
  }
  /* La palabra «MiSan» en Fraunces, en trazos (igual que la maqueta). */
  var LETRAS = [
    ['translate(0.00 25.43) scale(0.01300 -0.01300)', 'M981 336 835 325 1157 1246Q1189 1339 1228.5 1369.5Q1268 1400 1337 1400H1625Q1672 1400 1694.0 1378.0Q1716 1356 1716 1317Q1716 1287 1703.5 1265.5Q1691 1244 1661 1228L1625 1213Q1594 1199 1582.5 1179.5Q1571 1160 1574 1118L1630 268Q1633 231 1643.5 214.0Q1654 197 1676 187L1715 172Q1739 161 1752.5 140.5Q1766 120 1766 87Q1766 49 1744.0 24.5Q1722 0 1675 0H1231Q1184 0 1161.5 22.0Q1139 44 1139 83Q1139 113 1152.5 135.0Q1166 157 1195 172L1235 187Q1259 199 1269.5 215.0Q1280 231 1277 268L1207 1213L1325 1215L953 190Q923 105 893.5 79.5Q864 54 820 54Q790 54 765.0 62.5Q740 71 718.0 102.0Q696 133 672 198L306 1188L415 1203L348 275Q346 242 356.0 222.0Q366 202 401 181L439 162Q458 151 469.0 132.5Q480 114 480 86Q480 46 458.0 23.0Q436 0 388 0H120Q73 0 50.5 22.0Q28 44 28 83Q28 116 43.5 137.0Q59 158 91 175L124 187Q145 196 157.0 214.0Q169 232 172 270L235 1130Q237 1162 228.5 1179.5Q220 1197 190 1212L149 1228Q117 1246 104.5 1266.0Q92 1286 92 1317Q92 1400 184 1400H476Q539 1400 578.5 1370.0Q618 1340 648 1252Z'],
    ['translate(22.76 25.43) scale(0.01300 -0.01300)', 'M442 831V234Q442 191 448.5 174.0Q455 157 470 148L488 140Q507 126 517.5 109.5Q528 93 528 68Q528 36 509.0 18.0Q490 0 456 0H113Q79 0 60.0 18.0Q41 36 41 68Q41 93 51.0 109.5Q61 126 81 140L100 148Q114 157 121.0 174.0Q128 191 128 234V592Q128 628 120.0 642.5Q112 657 94 666L70 671Q48 684 38.5 698.0Q29 712 29 733Q29 758 44.0 776.0Q59 794 96 809L259 873Q304 891 329.0 897.5Q354 904 376 904Q408 904 425.0 884.0Q442 864 442 831ZM278 1001Q192 1001 141.5 1048.5Q91 1096 91 1176Q91 1256 141.5 1303.5Q192 1351 278 1351Q365 1351 415.0 1303.5Q465 1256 465 1176Q465 1096 415.0 1048.5Q365 1001 278 1001Z'],
    ['translate(29.29 25.43) scale(0.01300 -0.01300)', 'M598 -23Q527 -23 477.0 -10.5Q427 2 393.0 14.0Q359 26 336 26Q317 26 303.5 18.0Q290 10 278.5 0.5Q267 -9 253.0 -17.0Q239 -25 220 -25Q185 -25 166.0 -3.5Q147 18 137 64L82 329Q76 363 91.0 389.0Q106 415 141 425Q177 434 200.5 422.0Q224 410 249 366Q290 291 338.0 243.0Q386 195 445.0 172.0Q504 149 574 149Q658 149 709.0 191.5Q760 234 760 304Q760 351 738.5 389.5Q717 428 649.5 465.5Q582 503 446 548Q299 596 213.5 659.5Q128 723 91.0 807.5Q54 892 54 998Q54 1120 110.0 1215.5Q166 1311 269.0 1366.0Q372 1421 511 1421Q591 1422 644.5 1406.0Q698 1390 735.5 1374.0Q773 1358 801 1358Q827 1358 839.0 1374.5Q851 1391 865.5 1407.5Q880 1424 911 1424Q946 1424 965.5 1399.5Q985 1375 1005 1308L1086 1037Q1099 994 1088.0 966.0Q1077 938 1037 925Q998 913 970.5 927.5Q943 942 924 981Q882 1073 823.0 1132.0Q764 1191 695.5 1219.0Q627 1247 555 1247Q476 1247 428.5 1201.5Q381 1156 381 1086Q381 1040 403.5 1001.5Q426 963 497.0 922.5Q568 882 714 828Q855 776 936.5 713.5Q1018 651 1052.5 572.0Q1087 493 1087 391Q1087 274 1027.5 180.5Q968 87 859.0 32.0Q750 -23 598 -23Z'],
    ['translate(43.54 25.43) scale(0.01300 -0.01300)', 'M566 145V172L538 176V684Q538 733 515.0 760.0Q492 787 450 787Q416 787 394.5 771.0Q373 755 373 728V682Q373 612 332.0 575.0Q291 538 213 538Q140 538 106.0 570.5Q72 603 72 660Q72 723 121.0 779.5Q170 836 267.5 871.5Q365 907 509 907Q686 907 769.0 837.0Q852 767 852 644V225Q852 209 859.5 196.0Q867 183 887 183Q898 183 905.0 187.0Q912 191 919 197Q923 201 929.0 204.0Q935 207 943 207Q961 207 970.5 191.0Q980 175 980 153Q980 111 955.0 71.5Q930 32 883.0 6.0Q836 -20 771 -20Q682 -20 624.0 26.5Q566 73 566 145ZM39 204Q39 335 145.5 409.0Q252 483 437 483Q481 483 521.5 477.0Q562 471 589 459L559 360Q536 372 514.5 377.5Q493 383 466 383Q415 383 384.5 351.5Q354 320 354 267Q354 214 382.5 186.0Q411 158 459 158Q495 158 525.0 174.0Q555 190 572 213L594 118Q553 53 473.5 16.5Q394 -20 300 -20Q178 -20 108.5 42.5Q39 105 39 204Z'],
    ['translate(55.68 25.43) scale(0.01300 -0.01300)', 'M441 831V234Q441 187 446.5 168.5Q452 150 467 140L487 130Q519 106 519 68Q519 0 454 0H112Q79 0 59.5 18.0Q40 36 40 68Q40 93 50.5 109.5Q61 126 80 140L99 148Q114 157 120.5 173.5Q127 190 127 234V592Q127 628 119.0 642.5Q111 657 94 666L69 671Q47 684 37.5 698.0Q28 712 28 733Q28 758 43.0 776.0Q58 794 96 809L258 873Q303 891 328.0 897.5Q353 904 375 904Q408 904 424.5 884.0Q441 864 441 831ZM412 584 353 656 392 697Q501 813 591.0 860.0Q681 907 763 907Q878 907 942.5 832.0Q1007 757 1007 624V234Q1007 190 1013.5 173.5Q1020 157 1035 148L1054 140Q1073 126 1083.5 109.5Q1094 93 1094 68Q1094 36 1074.5 18.0Q1055 0 1022 0H680Q615 0 615 68Q615 106 647 130L667 140Q682 150 687.5 168.5Q693 187 693 234V544Q693 608 664.5 642.0Q636 676 584 676Q547 676 511.0 661.0Q475 646 442 613Z']
  ];
  function logoPalabra() {
    var g = svgEl('svg', { class: 'icono', width: 70, height: 32, viewBox: '0 0 70 32.1', role: 'img', 'aria-label': 'MiSan' });
    var grupo = svgEl('g', { fill: '#F7F2EE' });
    LETRAS.forEach(function (l) { grupo.appendChild(svgEl('path', { transform: l[0], d: l[1] })); });
    g.appendChild(grupo);
    return g;
  }
  function nivelDe(s) { return (yo && yo.permisos && yo.permisos[s]) | 0; }
  function mostrarEl(e, v) { e.hidden = !v; }

  function tonoEstadoSan(e) {
    e = String(e || '');
    if (/activ|curso/i.test(e)) { return 'tinta'; }
    if (/cerr|termin|final|cancel/i.test(e)) { return 'neutro'; }
    return 'oro';
  }

  function aviso(texto, malo) {
    var a = $('aviso');
    a.textContent = texto;
    a.className = 'aviso' + (malo ? ' aviso-error' : '');
    a.hidden = false;
    clearTimeout(tAviso);
    tAviso = setTimeout(function () { a.hidden = true; }, 5000);
  }

  function confirmar(titulo, texto, boton, peligro) {
    return new Promise(function (resolver) {
      var d = $('dlg');
      $('dlg-titulo').textContent = titulo;
      $('dlg-texto').textContent = texto;
      var si = $('dlg-si'), no = $('dlg-no');
      si.textContent = boton || 'Confirmar';
      si.className = 'btn ' + (peligro ? 'btn-peligro' : 'btn-principal');
      function fin(v) { si.onclick = null; no.onclick = null; d.onclose = null; if (d.open) { d.close(); } resolver(v); }
      si.onclick = function () { fin(true); };
      no.onclick = function () { fin(false); };
      d.onclose = function () { fin(false); };
      d.showModal();
      no.focus();
    });
  }

  /* ---------- Errores y llamadas ---------- */
  function Fallo(codigo, mensaje) { this.codigo = codigo; this.mensaje = mensaje || MENSAJES[codigo] || MENSAJES.otro; }
  function traducir(e) {
    var texto = [e && e.message, e && e.details, e && e.hint].join(' ');
    var codigos = ['falta_segundo_paso', 'sin_acceso', 'no_encontrado', 'ultimo_dueno', 'rol_invalido', 'dato_invalido'];
    for (var i = 0; i < codigos.length; i++) { if (texto.indexOf(codigos[i]) !== -1) { return new Fallo(codigos[i]); } }
    if (e && (e.status === 401 || /jwt|expired|not authenticated/i.test(texto))) { return new Fallo('sesion'); }
    return new Fallo('otro');
  }
  function rpc(fn, args) {
    return sb.rpc(fn, args || {}).then(function (r) {
      if (r.error) { throw traducir(r.error); }
      return r.data;
    }, function () { throw new Fallo('otro', 'No hay conexión con el servidor. Revisa tu internet.'); });
  }
  function errorEn(contenedor, e, alQuitar) {
    var f = e instanceof Fallo ? e : new Fallo('otro');
    if (f.codigo === 'falta_segundo_paso') { paso2(); return; }
    if (f.codigo === 'sesion') { cerrarSesion(MENSAJES.sesion); return; }
    if (f.codigo === 'sin_acceso') { refrescarYo(); }
    var p = h('p', { class: 'error', role: 'alert', text: f.mensaje });
    if (contenedor) { contenedor.insertBefore(p, contenedor.firstChild); } else { aviso(f.mensaje, true); }
    if (alQuitar) { alQuitar(); }
    return f;
  }
  function refrescarYo() {
    return rpc('admin_yo').then(function (d) {
      if (d && d.es) { yo = d; construirMenu(false); } else { cerrarSesion('Tu acceso ya no está activo.'); }
    }, function () {});
  }

  /* ---------- Vistas de entrada ---------- */
  var VISTAS = ['v-correo', 'v-codigo', 'v-mfa-alta', 'v-mfa-codigo', 'v-app'];
  /* QA se ve siempre; REAL solo con sesión dentro del panel (antes de entrar no queda ni texto ni clase). */
  function pintarEntorno(dentro) {
    var e = $('entorno');
    if (cfg.entorno === 'pruebas') { e.textContent = 'QA'; e.className = 'entorno entorno-qa'; mostrarEl(e, true); }
    else if (dentro) { e.textContent = 'REAL'; e.className = 'entorno entorno-real'; mostrarEl(e, true); }
    else { e.textContent = ''; e.className = 'entorno'; mostrarEl(e, false); }
  }
  function irA(id) {
    pintarEntorno(id === 'v-app');
    mostrarEl($('cargando'), false);
    VISTAS.forEach(function (v) { mostrarEl($(v), v === id); });
    var app = id === 'v-app';
    document.body.classList.toggle('en-app', app);
    mostrarEl($('salir'), app || id === 'v-mfa-alta' || id === 'v-mfa-codigo');
    mostrarEl($('quien'), app);
    if (id === 'v-app') { tocar(); }
    else if (id === 'v-correo') { clearTimeout(tIdle); }
    else { marcar(true); }
    var foco = { 'v-correo': 'in-correo', 'v-codigo': 'in-codigo', 'v-mfa-alta': 'in-mfa-alta', 'v-mfa-codigo': 'in-mfa-codigo' }[id];
    if (foco) { $(foco).focus(); }
  }
  function msg(id, texto) { var e = $(id); e.textContent = texto || ''; mostrarEl(e, !!texto); }

  var correoActual = '';
  function pedirCodigo(correo) {
    return sb.auth.signInWithOtp({ email: correo, options: { shouldCreateUser: false } }).then(function (r) {
      if (r.error && (r.error.status === 429 || /rate|seconds/i.test(r.error.message || ''))) {
        throw new Fallo('otro', 'Pediste un código hace muy poco. Espera un minuto y vuelve a intentar.');
      }
      /* Si el correo no existe, no lo decimos: se ve igual que si existiera. */
      return true;
    });
  }

  function enlazarEntrada() {
    $('f-correo').addEventListener('submit', function (ev) {
      ev.preventDefault();
      var c = $('in-correo').value.trim();
      msg('correo-error', '');
      if (!c || c.indexOf('@') < 1) { msg('correo-error', 'Escribe tu correo completo.'); return; }
      var b = ev.target.querySelector('button[type="submit"]'); b.disabled = true;
      pedirCodigo(c).then(function () {
        correoActual = c;
        $('codigo-correo').textContent = c;
        $('in-codigo').value = '';
        msg('codigo-error', '');
        irA('v-codigo');
      }, function (e) { msg('correo-error', e.mensaje || MENSAJES.otro); }).then(function () { b.disabled = false; });
    });
    $('f-codigo').addEventListener('submit', function (ev) {
      ev.preventDefault();
      var t = $('in-codigo').value.replace(/\s+/g, '');
      msg('codigo-error', '');
      if (!t) { msg('codigo-error', 'Escribe el código que te llegó.'); return; }
      var b = ev.target.querySelector('button[type="submit"]'); b.disabled = true;
      sb.auth.verifyOtp({ email: correoActual, token: t, type: 'email' }).then(function (r) {
        if (r.error) { msg('codigo-error', 'El código no es correcto o ya venció. Pide uno nuevo.'); return; }
        return trasSesion();
      }, function () { msg('codigo-error', 'No hay conexión con el servidor. Revisa tu internet.'); })
        .then(function () { b.disabled = false; });
    });
    $('codigo-otro').addEventListener('click', function () { irA('v-correo'); });
    $('f-mfa-alta').addEventListener('submit', function (ev) { ev.preventDefault(); verificarSegundoPaso('mfa-alta-error', 'in-mfa-alta', ev.target); });
    $('f-mfa-codigo').addEventListener('submit', function (ev) { ev.preventDefault(); verificarSegundoPaso('mfa-codigo-error', 'in-mfa-codigo', ev.target); });
    $('salir').addEventListener('click', function () { cerrarSesion(''); });
  }

  var factorId = null;
  function trasSesion() {
    return rpc('admin_yo').then(function (d) {
      if (!d || !d.es) {
        return olvidarSesion().then(function () {
          irA('v-correo');
          msg('correo-aviso', 'Esta cuenta no tiene acceso.');
        });
      }
      yo = d;
      if (!d.segundo_paso) { return paso2(); }
      entrarApp();
    }, function (e) {
      if (e.codigo === 'sesion') { return cerrarSesion(MENSAJES.sesion); }
      irA('v-correo'); msg('correo-error', e.mensaje || MENSAJES.otro);
    });
  }

  function paso2() {
    return sb.auth.mfa.listFactors().then(function (r) {
      if (r.error) { throw r.error; }
      var verificados = (r.data && r.data.totp) || [];
      if (verificados.length) {
        factorId = verificados[0].id;
        $('in-mfa-codigo').value = ''; msg('mfa-codigo-error', '');
        irA('v-mfa-codigo');
        return;
      }
      var colgados = ((r.data && r.data.all) || []).filter(function (f) { return f.factor_type === 'totp' && f.status !== 'verified'; });
      return Promise.all(colgados.map(function (f) { return sb.auth.mfa.unenroll({ factorId: f.id }); })).then(function () {
        return sb.auth.mfa.enroll({ factorType: 'totp' });
      }).then(function (e) {
        if (e.error) { throw e.error; }
        factorId = e.data.id;
        var qr = String(e.data.totp.qr_code || '');
        var pref = qr.indexOf('<svg') > 0 ? qr.slice(0, qr.indexOf('<svg')) : '';
        /* El dibujo viene como SVG; se codifica para que los # y < no rompan la dirección data:. */
        $('qr').src = pref ? 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(qr.slice(pref.length)) : qr;
        var s = String(e.data.totp.secret || '');
        $('clave').textContent = s.replace(/(.{4})/g, '$1 ').trim();
        $('in-mfa-alta').value = ''; msg('mfa-alta-error', '');
        irA('v-mfa-alta');
      });
    }).catch(function () {
      irA('v-mfa-codigo');
      msg('mfa-codigo-error', 'No pudimos preparar el segundo paso. Intenta de nuevo en un momento.');
    });
  }

  function verificarSegundoPaso(idError, idCampo, form) {
    var code = $(idCampo).value.replace(/\s+/g, '');
    msg(idError, '');
    if (!code) { msg(idError, 'Escribe el código de 6 números.'); return; }
    var b = form.querySelector('button[type="submit"]'); b.disabled = true;
    sb.auth.mfa.challengeAndVerify({ factorId: factorId, code: code }).then(function (r) {
      if (r.error) { msg(idError, 'Ese código no es correcto o ya venció. Espera el siguiente e inténtalo otra vez.'); return; }
      return rpc('admin_yo').then(function (d) {
        if (!d || !d.es) { return cerrarSesion('Esta cuenta no tiene acceso.'); }
        yo = d;
        if (!d.segundo_paso) { msg(idError, 'No se pudo confirmar el segundo paso. Intenta de nuevo.'); return; }
        entrarApp();
      });
    }).catch(function (e) { msg(idError, (e && e.mensaje) || MENSAJES.otro); })
      .then(function () { b.disabled = false; });
  }

  function cerrarSesion(mensaje) {
    clearTimeout(tIdle);
    yo = null; gen++;
    var fin = function () {
      vaciar($('panel')); vaciar($('menu'));
      $('in-correo').value = '';
      irA('v-correo');
      msg('correo-aviso', mensaje || '');
    };
    return olvidarSesion().then(fin);
  }

  /* Cierra en el servidor si puede y, pase lo que pase, borra los tokens de este navegador. */
  function borrarRastros() {
    [window.sessionStorage, window.localStorage].forEach(function (alm) {
      try {
        Object.keys(alm).filter(function (k) { return k.indexOf('sb-') === 0; }).forEach(function (k) { alm.removeItem(k); });
        if (alm === window.sessionStorage) { alm.removeItem(MARCA); }
      } catch (e) { /* almacenamiento no disponible */ }
    });
    ultimaMarca = 0;
  }
  function olvidarSesion() {
    var nada = function () {};
    return Promise.resolve().then(function () { return sb.auth.signOut(); }).catch(nada)
      .then(function () { return sb.auth.signOut({ scope: 'local' }); }).catch(nada)
      .then(borrarRastros);
  }

  function marcar(forzar) {
    var n = Date.now();
    if (!forzar && n - ultimaMarca < 15000) { return; }
    ultimaMarca = n;
    try { window.sessionStorage.setItem(MARCA, String(n)); } catch (e) { /* sin almacenamiento */ }
  }
  function marcaVencida() {
    var v = 0;
    try { v = +window.sessionStorage.getItem(MARCA); } catch (e) { v = 0; }
    return !v || Date.now() - v > INACTIVIDAD_MS;
  }
  function tocar() {
    marcar(false);
    clearTimeout(tIdle);
    tIdle = setTimeout(function () { cerrarSesion(MSG_INACTIVO); }, INACTIVIDAD_MS);
  }

  /* ---------- Aplicación ---------- */
  function entrarApp() {
    agregar(vaciar($('quien')), [h('span', { class: 'avatar', 'aria-hidden': 'true', text: iniciales(yo.nombre) }),
      h('span', { class: 'quien-texto' }, h('span', { class: 'quien-nombre', text: yo.nombre || '' }),
        h('span', { class: 'quien-rol', text: (ROLES[yo.rol] && ROLES[yo.rol].n) || bonito(yo.rol) }))]);
    irA('v-app');
    construirMenu(true);
  }
  function construirMenu(navegar) {
    var visibles = SECCIONES.filter(function (s) { return nivelDe(s.id) >= 1; });
    var menu = vaciar($('menu'));
    visibles.forEach(function (s) {
      menu.appendChild(h('button', { type: 'button', 'data-sec': s.id, on: { click: function () { mostrar(s.id); } } },
        icono(s.id, 22), h('span', { text: s.titulo })));
    });
    contarReportesAbiertos();
    if (!visibles.length) {
      vaciar($('panel')).appendChild(h('p', { class: 'vacio', text: 'Tu cuenta todavía no tiene secciones habilitadas. Pídele al dueño que te dé acceso.' }));
      return;
    }
    var actual = (location.hash || '').replace('#', '');
    var ok = visibles.some(function (s) { return s.id === actual; });
    if (navegar || !ok) { mostrar(ok ? actual : visibles[0].id); } else { marcarMenu(actual); }
  }
  function marcarMenu(id) {
    Array.prototype.forEach.call($('menu').children, function (b) {
      if (b.getAttribute('data-sec') === id) { b.setAttribute('aria-current', 'page'); } else { b.removeAttribute('aria-current'); }
    });
  }
  /* Contador rojo de Reportes en el menú (::after, así el texto del botón sigue siendo el título). */
  function marcarAbiertos(n) {
    var b = $('menu').querySelector('button[data-sec=reportes]');
    if (!b) { return; }
    if (n > 0) { b.setAttribute('data-cuenta', n > 99 ? '99+' : String(n)); } else { b.removeAttribute('data-cuenta'); }
  }
  function contarReportesAbiertos() {
    if (nivelDe('reportes') < 1) { return; }
    rpc('admin_reportes', { p_estado: 'abierto', p_limite: 1, p_desde: 0 }).then(function (d) { marcarAbiertos((d && d.total) | 0); }, function () {});
  }
  var RENDER = {};
  function mostrar(id) {
    if (nivelDe(id) < 1) { return; }
    gen++;
    var mi = gen;
    if (location.hash !== '#' + id) { history.replaceState(null, '', '#' + id); }
    marcarMenu(id);
    var panel = vaciar($('panel'));
    panel.className = 'panel';
    var tit = SECCIONES.filter(function (s) { return s.id === id; })[0].titulo;
    var cab = { acciones: h('div', { class: 'cab-acciones' }) };
    panel.appendChild(h('header', { class: 'cab' },
      h('div', { class: 'cab-texto' }, id === 'resumen' ? h('p', { class: 'cab-linea', text: hoyLargo() }) : null,
        h('h2', { text: tit }), SUBTITULOS[id] ? h('p', { class: 'cab-sub', text: SUBTITULOS[id] }) : null),
      cab.acciones));
    var cuerpo = h('div', { class: 'cuerpo' }, h('p', { class: 'cargando', text: 'Cargando…' }));
    panel.appendChild(cuerpo);
    panel.focus({ preventScroll: true });
    Promise.resolve().then(function () { return RENDER[id](cuerpo, function () { return mi === gen; }, cab); })
      .catch(function (e) { if (mi === gen) { vaciar(cuerpo); errorEn(cuerpo, e); } });
  }

  /* ---------- Piezas de página ---------- */
  /* Título de bloque: Fraunces con raya de tinta debajo; «nota» va a la derecha. */
  function titulo(texto, nota, grande) {
    return h('div', { class: 'titulo' + (grande ? ' titulo-grande' : '') }, h('h3', { text: texto }), nota ? h('span', { class: 'titulo-nota', text: nota }) : null);
  }
  function celda(texto, rotulo, clase) { return h('span', { class: 'celda' + (clase ? ' ' + clase : ''), 'data-rotulo': rotulo || null, text: texto }); }
  function diaYHora(iso) { return h('span', { class: 'dia' }, h('span', { class: 'dia-fecha', text: diaCorto(iso) }), h('span', { class: 'dia-hora', text: hora(iso) })); }
  function tablaCab(columnas) { return h('div', { class: 'tabla-cab', 'aria-hidden': 'true' }, columnas.map(function (t) { return h('span', { text: t }); })); }
  function tabla(clase, columnas, filas) {
    return h('div', { class: 'tabla ' + clase }, tablaCab(columnas), h('div', { class: 'lista' }, filas));
  }
  function vacioGrande(titulo1, texto, nombreIcono) {
    return h('div', { class: 'vacio-grande' }, icono(nombreIcono || 'listo', 28), h('strong', { text: titulo1 }), texto ? h('span', { text: texto }) : null);
  }

  /* ---------- Resumen ---------- */
  RENDER.resumen = function (c, vivo, cab) {
    return rpc('admin_resumen').then(function (d) {
      if (!vivo()) { return; }
      vaciar(c);
      var p = d.pagos || {}, a = d.avisos || {}, s = d.salud || {}, rep = d.reportes || {}, per = d.personas || {};
      var textoS = { bien: 'Servidor bien', aviso: 'Servidor con aviso', falla: 'Servidor con falla' }[s.estado] || 'Servidor sin datos';
      vaciar(cab.acciones).appendChild(h('div', { class: 'salud salud-' + ({ bien: 'bien', aviso: 'aviso', falla: 'falla' }[s.estado] || 'nada') },
        h('span', { class: 'salud-icono' }, icono('servidor', 20)), h('span', { class: 'salud-estado', text: textoS }),
        h('span', { class: 'salud-texto', text: s.cuando ? 'revisado ' + cuando(s.cuando) : 'todavía sin revisiones' })));

      /* Pide tu atención: la oscura es la primera que tenga más de cero; las que están en cero, tranquilas. */
      var items = [
        { n: rep.abiertos, uno: 'reporte abierto', varios: 'reportes abiertos', texto: 'Sin responder.', icono: 'reportes', ir: 'reportes' },
        { n: p.esperando_revision, uno: 'pago por revisar', varios: 'pagos por revisar', texto: 'Esperan que quien cobra los confirme.', icono: 'pagos', ir: null },
        { n: a.fallidos_24h, uno: 'aviso fallido', varios: 'avisos fallidos', texto: 'En las últimas 24 horas.', icono: 'avisos', ir: 'avisos' }
      ];
      c.appendChild(titulo('Pide tu atención', null, true));
      var oscura = null;
      items.forEach(function (it) { if (oscura === null && it.n > 0) { oscura = it; } });
      if (!oscura) {
        c.appendChild(h('p', { class: 'nada-pendiente' }, icono('listo', 22), 'Nada pide tu atención ahora.'));
      } else {
        c.appendChild(h('div', { class: 'atenciones' }, items.map(function (it) {
          var va = it.ir && nivelDe(it.ir) >= 1;
          var clase = 'atencion' + (it === oscura ? ' atencion-oscura' : '') + (it.n > 0 ? '' : ' atencion-cero');
          return h(va ? 'button' : 'div', { type: va ? 'button' : null, class: clase, on: va ? { click: function () { mostrar(it.ir); } } : null },
            h('span', { class: 'atencion-iconos' }, icono(it.icono, 22), va ? h('span', { class: 'atencion-flecha' }, icono('adelante', 18)) : null),
            h('span', { class: 'atencion-cifra', text: num(it.n) }),
            h('span', { class: 'atencion-rotulo', text: it.n === 1 ? it.uno : it.varios }),
            h('span', { class: 'atencion-texto', text: it.texto }));
        })));
      }

      /* De un vistazo */
      var estados = Object.keys(d.sanes || {});
      var orden = ['activo', 'formando', 'en_formacion', 'terminado', 'cerrado', 'cancelado'];
      estados.sort(function (x, y) { var i = orden.indexOf(x), j = orden.indexOf(y); return (i < 0 ? 99 : i) - (j < 0 ? 99 : j); });
      var totalSanes = estados.reduce(function (t, k) { return t + (+d.sanes[k] || 0); }, 0);
      function cifra(valor, rotulo, sub) {
        return h('div', { class: 'cifra' }, h('p', { class: 'cifra-valor', text: num(valor) }), h('p', { class: 'cifra-rotulo', text: rotulo }), h('p', { class: 'cifra-sub', text: sub }));
      }
      c.appendChild(h('div', { class: 'bloque' }, titulo('De un vistazo', null, true),
        h('div', { class: 'vistazo' },
          cifra(per.total, 'Personas', num(per.nuevas_7d) + (per.nuevas_7d === 1 ? ' nueva' : ' nuevas') + ' en 7 días'),
          cifra(d.sanes ? totalSanes : null, 'Sanes', num((d.sanes || {}).activo || 0) + ' en marcha'),
          cifra(p.confirmados_7d, 'Pagos confirmados', 'en 7 días'),
          cifra(p.confirmados_30d, 'Pagos confirmados', 'en 30 días'),
          cifra(a.enviados_24h, 'Avisos enviados', 'en 24 h · ' + num(a.pendientes) + ' en cola'))));

      /* Sanes por estado: la barra de una línea con sus tramos y la lista debajo */
      var izq = h('div', { class: 'bloque' }, titulo('Sanes por estado'));
      if (estados.length && totalSanes > 0) {
        var barra = h('div', { class: 'barra-sanes', role: 'img', 'aria-label': estados.map(function (k) { return num(d.sanes[k]) + ' ' + estadoSan(k, true).texto.toLowerCase(); }).join(', ') });
        var ls = h('ul', { class: 'estados-sanes' });
        estados.forEach(function (k) {
          var x = estadoSan(k, true);
          if (+d.sanes[k] > 0) {
            var tramo = h('span', { class: 'tono-' + x.tono });
            tramo.style.setProperty('flex-grow', String(+d.sanes[k]));
            barra.appendChild(tramo);
          }
          ls.appendChild(h('li', null, h('span', { class: 'muestra tono-' + x.tono, 'aria-hidden': 'true' }), h('span', { text: x.texto }),
            h('span', { class: 'cuantos', text: num(d.sanes[k]) })));
        });
        izq.appendChild(barra); izq.appendChild(ls);
      } else {
        izq.appendChild(h('p', { class: 'vacio', text: 'Todavía no hay sanes.' }));
      }
      var der = h('div', { class: 'bloque' }, titulo('Lo que está en línea'));
      if ((d.versiones || []).length) {
        der.appendChild(h('ul', { class: 'en-linea' }, d.versiones.map(function (v) {
          return h('li', null, h('span', { class: 'pieza', text: PIEZAS[v.pieza] || bonito(v.pieza) }), h('span', { class: 'pieza-version', text: v.version }),
            h('span', { class: 'pieza-cuando', text: String(v.sha || '').slice(0, 7) + ' · ' + cuando(v.cuando) }));
        })));
      } else {
        der.appendChild(h('p', { class: 'vacio', text: 'Todavía no hay publicaciones anotadas.' }));
      }
      c.appendChild(h('div', { class: 'dos-columnas' }, izq, der));
    });
  };

  /* ---------- Listas con «Ver más» ---------- */
  /* o.columnas + o.clase: la lista va como tabla; o.pie(desde, total): texto del pie; o.vacioGrande(): vacío claro. */
  function listaPaginada(destino, o) {
    vaciar(destino);
    var lista = h('div', { class: 'lista' });
    var pie = h('div', { class: 'pie-lista' });
    var caja = o.columnas ? h('div', { class: 'tabla ' + (o.clase || '') }, tablaCab(o.columnas), lista) : lista;
    destino.appendChild(caja); destino.appendChild(pie);
    var desde = 0, total = 0, cargando = false;
    function cargar() {
      if (cargando) { return Promise.resolve(); }
      cargando = true;
      return o.pedir(desde).then(function (d) {
        total = d.total || 0;
        var primera = !desde;
        (d.filas || []).forEach(function (f) { lista.appendChild(o.fila(f)); });
        desde += (d.filas || []).length;
        vaciar(pie);
        if (!desde && o.vacioGrande) { vaciar(destino).appendChild(o.vacioGrande()); }
        else if (!desde) { pie.appendChild(h('span', { class: 'vacio', text: o.vacio })); }
        else {
          pie.appendChild(h('span', { class: 'tabular', text: o.pie ? o.pie(desde, total) : 'Mostrando ' + num(desde) + ' de ' + num(total) }));
          if (desde < total) { pie.appendChild(h('button', { type: 'button', class: 'btn btn-secundario btn-chico', text: 'Ver más', on: { click: function () { cargar(); } } })); }
        }
        if (primera && o.alCargar) { o.alCargar(d.filas || []); }
      }).catch(function (e) { errorEn(destino, e); }).then(function () { cargando = false; });
    }
    return cargar();
  }

  function pestanas(items, activa, alElegir) {
    var caja = h('div', { class: 'pestanas', role: 'tablist' });
    items.forEach(function (it) {
      caja.appendChild(h('button', { type: 'button', role: 'tab', 'aria-selected': it[0] === activa ? 'true' : 'false', text: it[1],
        on: { click: function () { alElegir(it[0]); } } }));
    });
    return caja;
  }

  /* ---------- Personas y sanes ---------- */
  RENDER.personas = function (c, vivo) {
    var tab = 'personas', busq = { personas: '', sanes: '' }, estadoSanElegido = '', estadosConocidos = [];
    var puedeResumen = nivelDe('resumen') >= 1;
    var pre = puedeResumen ? rpc('admin_resumen').then(function (d) { estadosConocidos = Object.keys((d && d.sanes) || {}); }, function () {}) : Promise.resolve();
    function pintar() {
      if (!vivo()) { return; }
      $('panel').classList.remove('con-ficha');
      vaciar(c);
      c.appendChild(pestanas([['personas', 'Personas'], ['sanes', 'Sanes']], tab, function (t) { tab = t; pintar(); }));
      var inp = h('input', { type: 'search', 'aria-label': tab === 'personas' ? 'Buscar persona' : 'Buscar san', placeholder: tab === 'personas' ? 'Nombre o correo' : 'Nombre del san', value: busq[tab], autocomplete: 'off' });
      var sel = null;
      if (tab === 'sanes' && estadosConocidos.length) {
        sel = h('select', { 'aria-label': 'Estado del san' }, h('option', { value: '', text: 'Todos los estados' }),
          estadosConocidos.map(function (e) { return h('option', { value: e, text: estadoSan(e, true).texto }); }));
        sel.value = estadoSanElegido;
      }
      var zona = h('div');
      var form = h('form', { class: 'buscar', role: 'search', on: { submit: function (ev) { ev.preventDefault(); busq[tab] = inp.value.trim(); if (sel) { estadoSanElegido = sel.value; } lista(); } } },
        h('span', { class: 'buscar-campo' }, icono('buscar', 18), inp), sel, h('button', { class: 'btn btn-secundario', type: 'submit', text: 'Buscar' }));
      c.appendChild(form); c.appendChild(zona);
      function lista() {
        if (tab === 'personas') {
          return listaPaginada(zona, {
            columnas: ['Persona', 'Sanes', 'Organiza', 'Desde'], clase: 't-personas',
            vacio: 'No encontramos personas con esa búsqueda.',
            pedir: function (d) { return rpc('admin_personas', { p_buscar: busq.personas, p_limite: 30, p_desde: d }); },
            fila: function (f) {
              return h('button', { type: 'button', class: 'fila', on: { click: function () { fichaPersona(c, f.id, pintar, vivo); } } },
                h('span', { class: 'celda-principal' }, h('span', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), f.de_prueba ? etiqueta('Prueba', 'neutro') : null),
                  h('span', { class: 'fila-meta', text: f.correo || '—' })),
                celda(num(f.sanes), 'Sanes', 'celda-num'), celda(num(f.organiza), 'Organiza', 'celda-num'), celda(fecha(f.desde), 'Desde'));
            }
          });
        }
        return listaPaginada(zona, {
          columnas: ['San', 'Estado', 'Miembros', 'Cuota', 'Próxima fecha'], clase: 't-sanes',
          vacio: 'No encontramos sanes con esa búsqueda.',
          pedir: function (d) { var a = { p_buscar: busq.sanes, p_limite: 30, p_desde: d }; if (estadoSanElegido) { a.p_estado = estadoSanElegido; } return rpc('admin_sanes', a); },
          fila: function (f) {
            return h('button', { type: 'button', class: 'fila', on: { click: function () { fichaSan(c, f.id, pintar, vivo); } } },
              h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), h('span', { class: 'fila-meta', text: 'Organiza ' + (f.organiza || '—') })),
              h('span', { class: 'celda pildoras' }, pildoraSan(f.estado), f.plus ? etiqueta('Plus', 'plus') : null),
              celda(num(f.miembros), 'Miembros', 'celda-num'), celda(dinero(f.cuota), 'Cuota', 'celda-num'),
              celda(f.proxima_fecha ? fechaDia(f.proxima_fecha) : 'Sin fecha', 'Próxima'));
          }
        });
      }
      lista();
    }
    return pre.then(pintar);
  };
  function plural(n, uno, varios) { return num(n) + ' ' + (n === 1 ? uno : varios); }

  function fichaBase(c, volverTexto, volver) {
    vaciar(c);
    $('panel').classList.add('con-ficha');
    c.appendChild(h('button', { type: 'button', class: 'btn btn-texto volver', on: { click: function () { $('panel').classList.remove('con-ficha'); volver(); } } },
      icono('atras', 18), volverTexto));
    var cuerpo = h('div', { class: 'cuerpo' }, h('p', { class: 'cargando', text: 'Cargando…' }));
    c.appendChild(cuerpo);
    return cuerpo;
  }
  function datos(pares) {
    var dl = h('dl', { class: 'datos' });
    pares.forEach(function (p) { dl.appendChild(h('div', null, h('dt', { text: p[0] }), h('dd', null, p[1]))); });
    return dl;
  }

  function fichaPersona(c, id, volver, vivo, volverTexto) {
    var cuerpo = fichaBase(c, volverTexto || 'Volver a la lista', volver);
    rpc('admin_persona', { p_id: id }).then(function (p) {
      if (!vivo()) { return; }
      vaciar(cuerpo);
      cuerpo.appendChild(h('div', { class: 'ficha-cab' }, h('span', { class: 'avatar', 'aria-hidden': 'true', text: iniciales(p.nombre) }),
        h('div', { class: 'ficha-cab-texto' }, h('h2', { text: p.nombre || 'Sin nombre' }),
          p.acceso ? h('div', { class: 'pildoras' }, etiqueta('Entra al back office', 'oro')) : null)));
      cuerpo.appendChild(datos([
        ['Correo', p.correo || '—'], ['Teléfono', p.telefono || '—'], ['En MiSan desde', fecha(p.desde)],
        ['Acceso al back office', p.acceso ? ((ROLES[p.acceso.rol] && ROLES[p.acceso.rol].n) || bonito(p.acceso.rol)) : 'Ninguno']
      ]));
      cuerpo.appendChild(h('p', { class: 'sub', text: 'Ver esta ficha queda anotado en la bitácora.' }));
      var filas = (p.sanes || []).map(function (s) {
        return h('button', { type: 'button', class: 'fila', on: { click: function () { fichaSan(c, s.id, function () { fichaPersona(c, id, volver, vivo, volverTexto); }, vivo, 'Volver a ' + (p.nombre || 'la persona')); } } },
          h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: s.nombre })),
          h('span', { class: 'celda' }, pildoraSan(s.estado)),
          h('span', { class: 'celda fila-meta', text: s.papel === 'organiza' ? 'Lo organiza' : 'Participa' }));
      });
      cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Sanes'), filas.length ? tabla('t-sanes-persona', ['San', 'Estado', 'Papel'], filas) : h('p', { class: 'vacio', text: 'No está en ningún san.' })));
    }).catch(function (e) { vaciar(cuerpo); errorEn(cuerpo, e); });
  }

  function fichaSan(c, id, volver, vivo, volverTexto) {
    var cuerpo = fichaBase(c, volverTexto || 'Volver a la lista', volver);
    function cargar() {
      return rpc('admin_san', { p_id: id }).then(function (s) {
        if (!vivo()) { return; }
        vaciar(cuerpo);
        var plus = s.plus || {};
        cuerpo.appendChild(h('div', { class: 'ficha-cab' }, h('div', { class: 'ficha-cab-texto' }, h('h2', { text: s.nombre || 'Sin nombre' }),
          h('div', { class: 'pildoras' }, pildoraSan(s.estado), plus.activo ? etiqueta('Plus', 'plus') : null))));
        var org = s.organiza || {};
        cuerpo.appendChild(datos([
          ['Lo organiza', org.id ? h('button', { type: 'button', class: 'enlace', text: org.nombre || 'Ver persona', on: { click: function () { fichaPersona(c, org.id, function () { fichaSan(c, id, volver, vivo, volverTexto); }, vivo, 'Volver a ' + (s.nombre || 'el san')); } } }) : '—'],
          ['Cuota', dinero(s.cuota)],
          ['Plus', plus.activo ? 'Activo' + (plus.hasta ? ' hasta ' + fechaDia(plus.hasta) : ' sin fecha de fin') : 'No tiene']
        ]));
        if (nivelDe('personas') >= 2) {
          var hasta = h('input', { type: 'date', id: 'plus-hasta' });
          var activar = h('button', { type: 'button', class: 'btn btn-principal', text: plus.activo ? 'Cambiar fecha de Plus' : 'Activar Plus', on: { click: function () {
            var h2 = hasta.value || null;
            confirmar(plus.activo ? 'Cambiar el Plus' : 'Activar Plus', (plus.activo ? 'Se cambiará el Plus de «' : 'Se activará Plus para «') + s.nombre + '»' + (h2 ? ' hasta el ' + fechaDia(h2) + '.' : ' sin fecha de fin.') + ' Queda anotado en la bitácora.', plus.activo ? 'Cambiar' : 'Activar Plus').then(function (si) {
              if (si) { cambiarPlus({ p_id: id, p_activo: true, p_hasta: h2 }, 'Listo. Plus activo.'); }
            });
          } } });
          var botones = [h('label', { class: 'campo' }, h('span', { text: 'Plus hasta (opcional)' }), hasta), activar];
          if (plus.activo) {
            botones.push(h('button', { type: 'button', class: 'btn btn-peligro', text: 'Quitar Plus', on: { click: function () {
              confirmar('Quitar Plus', 'Se quitará Plus a «' + s.nombre + '». Queda anotado en la bitácora.', 'Quitar Plus', true).then(function (si) {
                if (si) { cambiarPlus({ p_id: id, p_activo: false }, 'Listo. Plus quitado.'); }
              });
            } } }));
          }
          cuerpo.appendChild(h('div', { class: 'ficha plus' },
            h('div', { class: 'plus-cab' }, h('h3', { text: 'MiSan Plus' }), plus.activo ? etiqueta('Activo', 'verde') : etiqueta('No tiene', 'neutro')),
            h('p', { class: 'ayuda', text: 'Cualquier cambio queda anotado en la bitácora.' }),
            h('div', { class: 'acciones' }, botones)));
        }
        var lm = (s.miembros || []).map(function (m) {
          return h('div', { class: 'fila' }, h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: m.nombre || 'Sin nombre' })),
            h('span', { class: 'celda fila-meta celda-num', text: plural(m.numeros, 'número', 'números') }));
        });
        cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Miembros'), lm.length ? tabla('t-miembros', ['Persona', 'Números'], lm) : h('p', { class: 'vacio', text: 'Todavía no tiene miembros.' })));
        var lf = (s.fechas || []).map(function (f) {
          var pg = f.pagos || {};
          return h('div', { class: 'fila' },
            h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: 'Fecha ' + f.n + ' · ' + fechaDia(f.fecha) })),
            h('span', { class: 'celda' }, etiqueta(f.entregada ? 'Entregada' : 'Pendiente', f.entregada ? 'verde' : 'neutro')),
            h('span', { class: 'celda fila-meta celda-ancha', text: num(pg.confirmados) + ' confirmados · ' + num(pg.esperando) + ' por revisar · ' + num(pg.pendientes) + ' sin pagar' }));
        });
        cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Fechas de entrega'), lf.length ? tabla('t-fechas', ['Fecha', 'Entrega', 'Pagos'], lf) : h('p', { class: 'vacio', text: 'Todavía no tiene fechas.' })));
      }).catch(function (e) { vaciar(cuerpo); errorEn(cuerpo, e); });
    }
    function cambiarPlus(args, ok) {
      rpc('admin_san_plus', args).then(function () { aviso(ok); return cargar(); }).catch(function (e) { errorEn(null, e); });
    }
    cargar();
  }

  /* ---------- Avisos ---------- */
  var PLANTILLAS = { recordatorio_pago: 'Recordatorio de pago', te_toca_cobrar: 'Te toca cobrar', pago_confirmado: 'Pago confirmado', pago_avisado: 'Pago avisado', pago_avisado_org: 'Pago avisado (a quien organiza)' };
  var PLANTILLA_PARA = {
    recordatorio_pago: 'La víspera de cada fecha, a quien le toca pagar.', te_toca_cobrar: 'El día de la fecha, a quien cobra.',
    pago_confirmado: 'A quien pagó, cuando le confirman el pago.', pago_avisado: 'A quien cobra, cuando alguien dice que ya pagó.',
    pago_avisado_org: 'A quien organiza, si no es quien cobra.'
  };
  var ESTADO_PLANTILLA = { approved: ['Aprobada', 'verde'], pending: ['En revisión', 'oro'], rejected: ['Rechazada', 'rojo'], paused: ['Pausada por Meta', 'rojo'], disabled: ['Desactivada', 'rojo'] };
  /* Cada canal: [nombre en plural, en singular, icono, femenino] (el canal «push»/«notificacion» se llama «Notificaciones») */
  var CANALES = {
    whatsapp: ['WhatsApp', 'WhatsApp', 'whatsapp', false], correo: ['Correo', 'Correo', 'correo', false],
    notificacion: ['Notificaciones', 'Notificación', 'telefono', true], push: ['Notificaciones', 'Notificación', 'telefono', true],
    sms: ['SMS', 'SMS', 'whatsapp', false]
  };
  function canal(k) { return CANALES[k] || [bonito(k), bonito(k), 'avisos', false]; }
  function metrica(valor, uno, varios, mala) {
    return h('div', { class: 'metrica' + (mala && valor > 0 ? ' metrica-mala' : '') }, h('p', { class: 'metrica-cifra', text: num(valor) }),
      h('p', { class: 'metrica-rotulo', text: valor === 1 ? uno : varios }));
  }
  function fichaCanal(clave, sub, estadoEl, metricas) {
    var c = canal(clave);
    return h('div', { class: 'ficha canal canal-' + clave },
      h('div', { class: 'canal-cab' }, h('span', { class: 'tesela', 'aria-hidden': 'true' }, icono(c[2], 20)),
        h('div', { class: 'canal-nombre' }, h('h3', { text: c[0] }), h('p', { text: sub })), estadoEl),
      h('div', { class: 'metricas' }, metricas));
  }

  function bloqueWhatsapp(wa, editar, recargar, cab, mensaje, lugar) {
    var estado = wa.numero_publico === null || wa.numero_publico === undefined ? ['Falta el número de MiSan', 'neutro'] : (wa.pausado ? ['En pausa', 'oro'] : ['Encendido', 'verde']);
    var hoy = wa.hoy || {};
    var caja = h('div', { class: 'wa' });
    if (mensaje && lugar !== 'limites') { caja.appendChild(h('p', { class: 'nota', role: 'status', text: mensaje })); }
    var tarjeta = fichaCanal('whatsapp', 'Hoy · ' + (wa.vinculados === 1 ? '1 persona conectada' : num(wa.vinculados) + ' personas conectadas'),
      h('span', { class: 'salud' }, etiqueta(estado[0], estado[1])),
      [metrica(hoy.enviados, 'enviado', 'enviados'), metrica(hoy.pendientes, 'en cola', 'en cola'), metrica(hoy.omitidos, 'omitido', 'omitidos'), metrica(hoy.fallidos, 'fallido', 'fallidos', true)]);
    var lp = h('div', { class: 'lista plantillas' });
    (wa.plantillas || []).forEach(function (p) {
      var e = p.estado === null || p.estado === undefined ? ['Sin registrar en Meta', 'neutro'] : (ESTADO_PLANTILLA[p.estado] || [String(p.estado), 'neutro']);
      lp.appendChild(h('div', { class: 'fila' }, h('span', { class: 'plantilla-texto' }, h('span', { class: 'fila-titulo', text: PLANTILLAS[p.nombre] || bonito(p.nombre) }),
        PLANTILLA_PARA[p.nombre] ? h('span', { class: 'plantilla-para', text: PLANTILLA_PARA[p.nombre] }) : null), etiqueta(e[0], e[1])));
    });
    var plantillas = h('div', { class: 'bloque' }, titulo('Plantillas en Meta', 'Meta las revisa antes de dejarlas salir.'),
      (wa.plantillas || []).length ? lp : h('p', { class: 'vacio', text: 'Todavía no hay plantillas registradas.' }));
    var limites = h('div', { class: 'ficha ficha-sombra limites' },
      h('div', { class: 'limites-cab' }, h('p', { class: 'kicker', text: 'Límites de WhatsApp' }),
        h('p', { class: 'ayuda', text: 'En un san de 27 personas, quien cobra recibe hasta 26 avisos en un día: el tope por persona tiene que cubrirlo.' })));
    if (mensaje && lugar === 'limites') { limites.appendChild(h('p', { class: 'nota', role: 'status', text: mensaje })); }
    var partes = { tarjeta: tarjeta, plantillas: plantillas, limites: limites, caja: caja };
    if (!editar) {
      limites.appendChild(h('dl', { class: 'limites-datos' },
        [['Tope de mensajes al día', num(wa.tope_diario)], ['Tope por persona al día', num(wa.tope_destino)],
          ['Número de WhatsApp de MiSan', wa.numero_publico || 'Sin número'], ['Gratis para todos hasta', wa.gratis_hasta ? fechaDia(wa.gratis_hasta) : 'Sin fecha']].map(function (p) {
          return h('div', null, h('dt', { text: p[0] }), h('dd', { text: p[1] }));
        })));
      return partes;
    }
    /* Pausar o reanudar: arriba a la derecha, dentro de un .wa (es lo que buscan las pruebas y el robot). */
    var zonaPausa = cab.acciones;
    zonaPausa.classList.add('wa', 'wa-pausa');
    function botonPausa() {
      vaciar(zonaPausa); zonaPausa.classList.remove('con-confirma');
      if (wa.pausado) {
        zonaPausa.appendChild(h('button', { type: 'button', class: 'btn btn-principal', on: { click: function () { guardar('wa_pausado', 'no', null); } } }, icono('seguir', 18), 'Reanudar los envíos de WhatsApp'));
      } else {
        zonaPausa.appendChild(h('button', { type: 'button', class: 'btn btn-secundario', on: { click: pedirConfirmacion } }, icono('pausa', 18), 'Pausar los envíos de WhatsApp'));
      }
    }
    function pedirConfirmacion() {
      vaciar(zonaPausa); zonaPausa.classList.add('con-confirma');
      zonaPausa.appendChild(h('div', { class: 'wa-confirma', role: 'alertdialog', 'aria-label': 'Confirmar pausa' },
        h('p', { text: 'Mientras esté en pausa no sale ningún WhatsApp. Lo que lleve más de 18 horas en cola ya no se envía.' }),
        h('div', { class: 'dlg-botones' },
          h('button', { type: 'button', class: 'btn btn-secundario', text: 'No', on: { click: botonPausa } }),
          h('button', { type: 'button', class: 'btn btn-principal', text: 'Sí, pausar', on: { click: function () { guardar('wa_pausado', 'si', null); } } }))));
      zonaPausa.querySelector('.btn-secundario').focus();
    }
    function guardar(clave, valor, errorEl) {
      if (errorEl) { errorEl.hidden = true; }
      return rpc('admin_avisos_guardar', { p_clave: clave, p_valor: valor }).then(function () { recargar('Guardado.', 'arriba'); })
        .catch(function (e) {
          if (e.codigo === 'dato_invalido' && errorEl) { errorEl.textContent = MENSAJES.dato_invalido; errorEl.hidden = false; }
          else { errorEn(errorEl ? null : caja, e); }
        });
    }
    botonPausa();
    var CAMPOS = [
      { clave: 'wa_tope_diario', rotulo: 'Tope de mensajes al día', atr: { type: 'number', inputmode: 'numeric', min: 1, max: 2000 }, valor: wa.tope_diario,
        ayuda: 'Entre 1 y 2000.', msg: 'Escribe un número entre 1 y 2000.', ok: function (v) { return /^\d+$/.test(v) && +v >= 1 && +v <= 2000; } },
      { clave: 'wa_tope_destino', rotulo: 'Tope por persona al día', atr: { type: 'number', inputmode: 'numeric', min: 1, max: 100 }, valor: wa.tope_destino,
        ayuda: 'Entre 1 y 100.', msg: 'Escribe un número entre 1 y 100.', ok: function (v) { return /^\d+$/.test(v) && +v >= 1 && +v <= 100; } },
      { clave: 'wa_numero_publico', rotulo: 'Número de WhatsApp de MiSan', atr: { type: 'text', inputmode: 'numeric', autocomplete: 'off' }, valor: wa.numero_publico,
        ayuda: 'Solo números, con el código del país.', msg: 'Solo números, con el código del país. Ejemplo: 18095550100.', ok: function (v) { return v === '' || /^[1-9]\d{7,14}$/.test(v); } },
      { clave: 'wa_gratis_hasta', rotulo: 'Gratis para todos hasta', atr: { type: 'date' }, valor: wa.gratis_hasta,
        ayuda: 'Después, solo MiSan Plus.', msg: 'Elige una fecha.', ok: function (v) { return /^\d{4}-\d{2}-\d{2}$/.test(v); } }
    ];
    var guardando = false;
    var errorGeneral = null;
    var enviar = h('button', { type: 'submit', class: 'btn btn-principal', text: 'Guardar cambios', disabled: true });
    var form = h('form', { class: 'wa-limites', novalidate: true });
    CAMPOS.forEach(function (c, i) {
      var id = 'lim-' + i;
      c.original = c.valor === null || c.valor === undefined ? '' : String(c.valor);
      c.inp = h('input', Object.assign({ id: id }, c.atr)); c.inp.value = c.original;
      c.err = h('p', { class: 'error', id: id + '-error', hidden: true });
      var desc = [];
      if (c.ayuda) { desc.push(id + '-ayuda'); }
      desc.push(id + '-error');
      c.inp.setAttribute('aria-describedby', desc.join(' '));
      c.inp.addEventListener('input', revisar); c.inp.addEventListener('change', revisar);
      form.appendChild(h('div', { class: 'wa-campo' },
        h('label', { for: id, text: c.rotulo }), c.inp,
        h('div', { class: 'wa-notas' }, c.ayuda ? h('p', { class: 'ayuda', id: id + '-ayuda', text: c.ayuda }) : null, c.err)));
    });
    form.appendChild(enviar);
    function revisar() {
      enviar.disabled = guardando || !CAMPOS.some(function (c) { return c.inp.value.trim() !== c.original; });
    }
    form.addEventListener('submit', function (ev) {
      ev.preventDefault();
      if (guardando) { return; }
      var primero = null;
      CAMPOS.forEach(function (c) {
        var mal = c.inp.value.trim() !== c.original && !c.ok(c.inp.value.trim());
        c.err.textContent = mal ? c.msg : ''; c.err.hidden = !mal;
        if (mal) { c.inp.setAttribute('aria-invalid', 'true'); if (!primero) { primero = c.inp; } } else { c.inp.removeAttribute('aria-invalid'); }
      });
      if (primero) { primero.focus(); return; }
      var cambios = {};
      CAMPOS.forEach(function (c) { var v = c.inp.value.trim(); if (v !== c.original) { cambios[c.clave] = v; } });
      if (!Object.keys(cambios).length) { return; }
      if (errorGeneral && errorGeneral.parentNode) { errorGeneral.parentNode.removeChild(errorGeneral); }
      errorGeneral = null;
      guardando = true; enviar.disabled = true; enviar.textContent = 'Guardando…';
      rpc('admin_avisos_guardar_varios', { p_cambios: cambios }).then(function () { recargar('Límites guardados.', 'limites'); })
        .catch(function (e) {
          guardando = false; enviar.textContent = 'Guardar cambios'; revisar();
          errorEn(form, e);
          errorGeneral = form.firstChild && form.firstChild.classList && form.firstChild.classList.contains('error') ? form.firstChild : null;
        });
    });
    limites.appendChild(form);
    return partes;
  }

  /* ---------- Consumo de WhatsApp (tarjeta de Avisos; datos que trae el servidor, nunca la llave de Meta) ---------- */
  var MESES_LARGO = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
  var MESES_CORTO = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  var LIMITES_WA = { TIER_250: '250 personas', TIER_2K: '2,000 personas', TIER_10K: '10,000 personas', TIER_100K: '100,000 personas', TIER_UNLIMITED: 'Sin límite' };
  var CALIDAD_WA = { GREEN: ['Buena', 'verde'], YELLOW: ['Regular', 'ambar'], RED: ['Baja', 'rojo'] };
  function mesEnPalabras(m) {
    var p = String(m || '').split('-'), i = +p[1] - 1;
    return (p.length >= 2 && i >= 0 && i < 12 && +p[0]) ? MESES_LARGO[i] + ' ' + p[0] : '';
  }
  function diaMes(s) {
    var p = String(s || '').slice(0, 10).split('-'), i = +p[1] - 1;
    return (p.length === 3 && i >= 0 && i < 12) ? (+p[2]) + ' ' + MESES_CORTO[i] : '';
  }
  function dosDecimales(n) { return Number(n || 0).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  /* «hace 12 min», «hace 3 h», «ayer», «hace 4 días» */
  function haceCuanto(iso) {
    var d = new Date(iso);
    if (!iso || isNaN(d)) { return ''; }
    var min = Math.max(0, Math.round((Date.now() - d.getTime()) / 60000));
    if (min < 1) { return 'hace un momento'; }
    if (min < 60) { return 'hace ' + min + ' min'; }
    if (min < 60 * 24) { return 'hace ' + Math.floor(min / 60) + ' h'; }
    var dias = Math.floor(min / 1440);
    return dias === 1 ? 'ayer' : 'hace ' + dias + ' días';
  }
  function consumoFila(rotulo, cantidad, notaTexto, notaClase, parte, total, barraClase) {
    var pct = total > 0 ? Math.max(0, Math.min(100, Math.round(parte / total * 100))) : 0;
    var relleno = h('span', { class: 'consumo-relleno ' + barraClase });
    relleno.style.width = pct + '%';
    return h('div', { class: 'consumo-fila' },
      h('p', { class: 'consumo-fila-rotulo', text: rotulo }),
      h('p', { class: 'consumo-fila-valor' }, h('strong', { text: num(cantidad) }), h('span', { class: notaClase, text: notaTexto })),
      h('span', { class: 'consumo-barra', 'aria-hidden': 'true' }, relleno));
  }
  function consumoGrafica(dias, mes, total) {
    var maximo = 0;
    dias.forEach(function (x) { maximo = Math.max(maximo, +x.enviados || 0); });
    var barras = h('div', { class: 'consumo-barras' });
    dias.forEach(function (x) {
      var n = +x.enviados || 0, b = h('span', { class: 'consumo-dia' + (n > 0 ? '' : ' consumo-dia-vacio') });
      if (n > 0 && maximo > 0) { b.style.height = Math.max(3, Math.round(n / maximo * 100)) + '%'; }
      barras.appendChild(b);
    });
    var alt = 'Enviados por día' + (mes ? ' en ' + mes : '') + ': ' + num(total) + ' en total' + (maximo > 0 ? ', máximo ' + num(maximo) + ' en un día' : ', ninguno todavía') + '.';
    barras.setAttribute('role', 'img'); barras.setAttribute('aria-label', alt);
    return h('div', { class: 'consumo-grafica' }, h('p', { class: 'consumo-kicker', text: 'Enviados por día' }), barras,
      dias.length ? h('div', { class: 'consumo-ejes', 'aria-hidden': 'true' },
        h('span', { text: diaMes(dias[0].dia) }), maximo > 0 ? h('span', { text: 'máximo ' + num(maximo) }) : null, h('span', { text: dias.length > 1 ? diaMes(dias[dias.length - 1].dia) : '' })) : null);
  }
  function tarjetaConsumo(d) {
    d = d || {};
    var mes = mesEnPalabras(d.mes), enviados = +d.enviados || 0, moneda = d.moneda;
    var costoTxt = moneda === 'USD' ? 'US$' + dosDecimales(d.costo) : (moneda ? dosDecimales(d.costo) + ' ' + moneda : dosDecimales(d.costo));
    var costoCifra = moneda === 'USD' ? [h('span', { class: 'consumo-moneda', text: 'US$' }), dosDecimales(d.costo)] : (moneda ? [dosDecimales(d.costo), h('span', { class: 'consumo-moneda consumo-moneda-fin', text: moneda })] : dosDecimales(d.costo));
    function cifra(valor, rotulo) { return h('div', { class: 'consumo-cifra' }, h('p', { class: 'consumo-cifra-valor' }, valor), h('p', { class: 'consumo-cifra-rotulo', text: rotulo })); }
    var calidad = CALIDAD_WA[d.calidad];
    var pie = d.actualizado ? 'Datos de Meta · actualizado ' + haceCuanto(d.actualizado) : 'Todavía no hay datos de Meta.';
    return h('section', { class: 'ficha consumo', 'aria-label': 'Consumo de WhatsApp' },
      h('div', { class: 'consumo-cab' }, h('h3', { text: 'Consumo de WhatsApp' }), mes ? h('p', { class: 'consumo-mes', text: mes }) : null),
      h('div', { class: 'consumo-cifras' }, cifra(num(d.recibidos || 0), 'Recibidos'), cifra(num(enviados), 'Enviados'), cifra(costoCifra, 'Costo')),
      h('div', { class: 'consumo-filas' },
        consumoFila('Dentro de la conversación', d.gratis || 0, 'gratis', 'consumo-gratis', +d.gratis || 0, enviados, 'consumo-relleno-gratis'),
        consumoFila('Avisos fuera de la conversación', d.con_costo || 0, costoTxt, 'consumo-costo', +d.con_costo || 0, enviados, 'consumo-relleno-costo')),
      consumoGrafica(Array.isArray(d.por_dia) ? d.por_dia : [], mes, enviados),
      h('dl', { class: 'consumo-estado' },
        h('div', null, h('dt', { text: 'Límite diario' }), h('dd', { text: LIMITES_WA[d.limite] || '—' })),
        h('div', null, h('dt', { text: 'Calidad del número' }),
          h('dd', null, h('span', { class: 'consumo-punto consumo-punto-' + (calidad ? calidad[1] : 'neutro'), 'aria-hidden': 'true' }), calidad ? calidad[0] : 'Sin datos'))),
      h('p', { class: 'consumo-pie', text: pie }));
  }
  /* Se pide aparte: si falla (o no hay permiso), solo esta tarjeta lo dice y el resto de Avisos sigue igual. */
  function cargarConsumo(lugar, vivo) {
    return rpc('admin_wa_consumo').then(function (d) {
      if (!vivo() || !lugar.isConnected) { return; }
      vaciar(lugar); lugar.appendChild(tarjetaConsumo(d));
    }).catch(function () {
      if (!vivo() || !lugar.isConnected) { return; }
      vaciar(lugar);
      lugar.appendChild(h('section', { class: 'ficha consumo consumo-sin' }, h('h3', { text: 'Consumo de WhatsApp' }),
        h('p', { class: 'vacio', text: 'No se pudo ver el consumo ahora. Vuelve a entrar a Avisos en un momento.' })));
    });
  }

  RENDER.avisos = function (c, vivo, cab) {
    return cargarAvisos(c, vivo, cab, '', '');
  };
  function cargarAvisos(c, vivo, cab, mensaje, lugar) {
    return rpc('admin_avisos').then(function (d) {
      if (!vivo()) { return; }
      vaciar(c); vaciar(cab.acciones); cab.acciones.className = 'cab-acciones';
      var wa = d.ajustes && d.ajustes.whatsapp;
      var partes = wa ? bloqueWhatsapp(wa, nivelDe('avisos') >= 2, function (m, l) { cargarAvisos(c, vivo, cab, m, l); }, cab, mensaje, lugar) : null;
      var caja = partes ? partes.caja : h('div', { class: 'wa-sin-ajustes' });
      var canales = h('div', { class: 'canales' }, partes ? partes.tarjeta : null);
      (d.por_canal || []).forEach(function (k) {
        if (k.canal === 'whatsapp' && wa) { return; }
        if (k.canal === 'sms' && !k.pendientes && !k.enviados_24h && !k.fallidos_24h) { return; }
        var fem = canal(k.canal)[3];
        canales.appendChild(fichaCanal(k.canal, 'Últimas 24 horas',
          h('span', { class: 'canal-estado' }, k.fallidos_24h > 0 ? etiqueta('Con fallos', 'rojo') : etiqueta('Sin fallos', 'verde')),
          [metrica(k.enviados_24h, fem ? 'enviada' : 'enviado', fem ? 'enviadas' : 'enviados'), metrica(k.pendientes, 'en cola', 'en cola'),
            metrica(k.fallidos_24h, fem ? 'fallida' : 'fallido', fem ? 'fallidas' : 'fallidos', true)]));
      });
      caja.appendChild(canales.children.length ? canales : h('p', { class: 'vacio', text: 'Todavía no hay avisos.' }));
      var lugarConsumo = h('div', { class: 'consumo-lugar' });
      if (wa) { caja.appendChild(lugarConsumo); }
      /* Últimos fallos: sin .lista/.fila, para que dentro de .wa esas filas sean solo las plantillas */
      var lf = h('ul', { class: 'fallos' });
      (d.ultimos_fallos || []).forEach(function (f) {
        var k = canal(f.canal);
        lf.appendChild(h('li', null, h('span', { class: 'tesela tesela-chica', 'aria-hidden': 'true' }, icono(k[2], 20)),
          h('span', { class: 'falla-texto' }, h('span', { class: 'falla-titulo', text: k[1] + ' · ' + (f.plantilla ? (PLANTILLAS[f.plantilla] || bonito(f.plantilla)) : 'sin plantilla') }),
            h('span', { class: 'falla-meta', text: (f.error || 'sin detalle') + ' · ' + cuando(f.creado) }))));
      });
      var fallos = h('div', { class: 'bloque' }, titulo('Últimos fallos'), (d.ultimos_fallos || []).length ? lf : h('p', { class: 'vacio', text: 'No hay fallos recientes.' }));
      caja.appendChild(h('div', { class: 'avisos-columnas' }, partes ? partes.plantillas : null, fallos));
      if (partes) { caja.appendChild(partes.limites); }
      else { caja.appendChild(h('div', { class: 'ficha limites' }, h('p', { class: 'kicker', text: 'Ajustes' }), h('p', { class: 'vacio', text: 'Todavía no hay ajustes que cambiar aquí.' }))); }
      c.appendChild(caja);
      if (wa) { cargarConsumo(lugarConsumo, vivo); }
    });
  }

  /* ---------- Reportes ---------- */
  var FILTROS_REPORTE = [['abierto', 'Abiertos', 'abiertos'], ['visto', 'Vistos', 'vistos'], ['resuelto', 'Resueltos', 'resueltos'], [null, 'Todos', 'reportes']];
  var ANCHO = window.matchMedia('(min-width: 1024px)');
  /* Reportes lleva arriba un selector «Reportes · Opiniones». «Reportes» es la vista de siempre. */
  RENDER.reportes = function (c, vivo) {
    var vista = 'reportes';
    var zona = h('div', { class: 'reportes-vista' });
    function elegirVista(v) {
      if (v === vista || !vivo()) { return; }
      vista = v;
      $('panel').classList.remove('con-ficha');
      var sub = $('panel').querySelector('.cab-sub');
      if (sub) { sub.textContent = v === 'opiniones' ? 'La nota y el comentario que la gente deja cuando la app le pregunta qué tal le va.' : SUBTITULOS.reportes; }
      pintarSelector();
      vaciar(zona);
      (v === 'opiniones' ? opiniones : reportesLista)(zona, vivo);
    }
    var selector = h('div', { class: 'selector-reportes' });
    function pintarSelector() {
      vaciar(selector).appendChild(pestanas([['reportes', 'Reportes'], ['opiniones', 'Opiniones']], vista, elegirVista));
    }
    pintarSelector();
    vaciar(c).appendChild(selector); c.appendChild(zona);
    reportesLista(zona, vivo);
  };
  function reportesLista(c, vivo) {
    var estado = 'abierto', elegidoId = null, cuentas = {};
    var editar = nivelDe('reportes') >= 2;
    var filtros = h('div', { class: 'filtros', role: 'group', 'aria-label': 'Qué reportes ver' });
    function pintarFiltros() {
      vaciar(filtros);
      FILTROS_REPORTE.forEach(function (f) {
        filtros.appendChild(h('button', { type: 'button', 'aria-pressed': f[0] === estado ? 'true' : 'false', on: { click: function () { estado = f[0]; elegidoId = null; pintar(); } } },
          f[1], f[0] && cuentas[f[0]] !== undefined ? h('span', { class: 'filtro-cuenta', text: num(cuentas[f[0]]) }) : null));
      });
    }
    /* Única lectura nueva del panel: cuántos hay en cada estado (p_limite 1). */
    function contar() {
      return Promise.all(ESTADOS_REPORTE.map(function (e) {
        return rpc('admin_reportes', { p_estado: e[0], p_limite: 1, p_desde: 0 }).then(function (d) { cuentas[e[0]] = (d && d.total) | 0; }, function () {});
      })).then(function () {
        if (!vivo()) { return; }
        pintarFiltros();
        if (cuentas.abierto !== undefined) { marcarAbiertos(cuentas.abierto); }
      });
    }
    function pintar() {
      if (!vivo()) { return; }
      $('panel').classList.remove('con-ficha');
      vaciar(c);
      pintarFiltros();
      c.appendChild(filtros);
      var lista = h('div', { class: 'reportes-lista' });
      var zona = h('div', { class: 'reportes-zona' }, lista);
      c.appendChild(zona);
      var ficha = null, filaElegida = null, porId = {};
      function colocar() {
        if (!ficha || !vivo() || !zona.isConnected) { ANCHO.removeEventListener('change', colocar); return; }
        if (ANCHO.matches) { zona.appendChild(ficha); }
        else if (filaElegida) { filaElegida.parentNode.insertBefore(ficha, filaElegida.nextSibling); }
      }
      ANCHO.addEventListener('change', colocar);
      function elegir(r, fila) {
        elegidoId = r.id;
        Array.prototype.forEach.call(lista.querySelectorAll('.reporte'), function (b) { b.setAttribute('aria-pressed', b === fila ? 'true' : 'false'); });
        var nueva = fichaReporte(r, editar, recargar, function () { verFicha(r); });
        if (ficha && ficha.parentNode) { ficha.parentNode.removeChild(ficha); }
        ficha = nueva; filaElegida = fila;
        colocar();
      }
      var f = FILTROS_REPORTE.filter(function (x) { return x[0] === estado; })[0];
      listaPaginada(lista, {
        columnas: ['Fecha', 'Persona', 'Qué dice', 'Estado'], clase: 't-reportes',
        vacioGrande: function () {
          return vacioGrande(estado ? 'No hay reportes ' + f[2] + '.' : 'Todavía no hay reportes.',
            estado === 'abierto' ? 'Cuando alguien escriba desde «Reportar un problema», aparece aquí.' : null, 'reportes');
        },
        pie: function (desde, total) {
          return num(desde) + ' de ' + num(total) + ' ' + (estado ? f[2] : (total === 1 ? 'reporte' : 'reportes')) + '.' +
            (estado === 'abierto' ? ' Los vistos y los resueltos están en sus pestañas.' : '');
        },
        pedir: function (d) { return rpc('admin_reportes', { p_estado: estado, p_limite: 50, p_desde: d }); },
        fila: function (r) {
          var fila = h('button', { type: 'button', class: 'fila reporte', 'aria-pressed': 'false', on: { click: function () { elegir(r, fila); } } },
            diaYHora(r.creado),
            quienReporta(r, 'reporte-persona'),
            h('span', { class: 'reporte-texto', text: loQueDice(r) }),
            h('span', { class: 'reporte-estado' }, pildoraReporte(r.estado)));
          porId[r.id] = fila;
          return fila;
        },
        alCargar: function (filas) {
          /* Al entrar queda elegido el primero (o el que estaba elegido, si sigue en la lista). */
          var r = filas.filter(function (x) { return x.id === elegidoId; })[0] || filas[0];
          if (r) { elegir(r, porId[r.id]); }
        }
      });
    }
    function recargar() { contar(); pintar(); }
    function verFicha(r) {
      fichaPersona(c, r.persona.id, pintar, vivo, 'Volver a Reportes');
    }
    contar();
    pintar();
  }

  /* ---------- Opiniones (la nota de 1 a 5 que la gente deja en la app) ---------- */
  function marcasPuntaje(n) {
    var caja = h('span', { class: 'marcas', role: 'img', 'aria-label': n + ' de 5' });
    for (var i = 1; i <= 5; i++) {
      var g = svgEl('svg', { class: 'estrella' + (i <= n ? ' llena' : ''), width: 18, height: 18, viewBox: '0 0 24 24', 'aria-hidden': 'true', focusable: 'false' });
      g.appendChild(svgEl('path', { d: 'M12.00,3.20 L14.35,9.16 L20.75,9.56 L15.80,13.64 L17.41,19.84 L12.00,16.40 L6.59,19.84 L8.20,13.64 L3.25,9.56 L9.65,9.16Z', 'stroke-linejoin': 'round' }));
      caja.appendChild(g);
    }
    return caja;
  }
  function opiniones(c, vivo) {
    var conPrueba = false;
    function pintar() {
      if (!vivo()) { return; }
      vaciar(c);
      var id = 'op-prueba';
      var caja = h('input', { type: 'checkbox', id: id, role: 'switch', class: 'interruptor-caja' });
      caja.checked = conPrueba;
      caja.addEventListener('change', function () { conPrueba = caja.checked; pintar(); });
      c.appendChild(h('div', { class: 'opiniones-barra' },
        h('label', { class: 'interruptor', for: id }, caja, h('span', { class: 'interruptor-pista', 'aria-hidden': 'true' }), h('span', { class: 'interruptor-texto', text: 'Incluir cuentas de prueba' }))));
      var resumen = h('div', { class: 'opiniones-resumen-lugar' });
      var lista = h('div', { class: 'opiniones-lista' });
      c.appendChild(resumen); c.appendChild(lista);
      listaPaginada(lista, {
        vacioGrande: function () { return h('p', { class: 'vacio', text: 'Todavía no hay opiniones.' }); },
        pie: function (desde, total) { return num(desde) + ' de ' + num(total) + ' ' + (total === 1 ? 'opinión' : 'opiniones') + '.'; },
        pedir: function (d) {
          return rpc('admin_opiniones', { p_limite: 50, p_desde: d, p_con_prueba: conPrueba }).then(function (r) {
            if (vivo() && !d) { resumenOpiniones(vaciar(resumen), r); }
            return r;
          });
        },
        fila: filaOpinion
      });
    }
    pintar();
  }
  function resumenOpiniones(lugar, r) {
    var total = (r && r.total) | 0;
    if (!total) { return; }
    var prom = Number(r.promedio);
    var pp = r.por_puntaje || {};
    var barras = h('ul', { class: 'opiniones-barras', 'aria-label': 'Opiniones por puntaje' });
    [5, 4, 3, 2, 1].forEach(function (n) {
      var cant = (pp[n] | 0), pct = Math.max(0, Math.min(100, Math.round(cant / total * 100)));
      var relleno = h('span', { class: 'barra-relleno' });
      relleno.style.width = pct + '%';
      barras.appendChild(h('li', { class: 'barra-fila' },
        h('span', { class: 'barra-num' }, h('span', { text: n }), h('span', { class: 'oculto-visual', text: ' de 5' })),
        h('span', { class: 'barra-pista', 'aria-hidden': 'true' }, relleno),
        h('span', { class: 'barra-cant', text: num(cant) })));
    });
    var ult = (r.ultimos_7_dias | 0);
    lugar.appendChild(h('section', { class: 'ficha ficha-sombra opiniones-resumen', 'aria-label': 'Resumen de opiniones' },
      h('div', { class: 'opiniones-nota' },
        h('p', { class: 'kicker', text: 'Promedio' }),
        h('p', { class: 'nota-grande' }, h('strong', { text: isNaN(prom) ? '—' : prom.toFixed(1) }), h('span', { text: ' de 5' })),
        h('p', { class: 'nota-cuenta', text: plural(total, 'opinión', 'opiniones') + ' · ' + num(ult) + ' en los últimos 7 días' })),
      barras));
  }
  function filaOpinion(o) {
    var meta = [o.momento ? bonito(o.momento) : null, o.version ? 'versión ' + o.version : null].filter(Boolean).join(' · ');
    var nombre = o.persona && o.persona.nombre;
    return h('div', { class: 'opinion' },
      h('div', { class: 'opinion-nota' }, marcasPuntaje(o.puntaje | 0), o.de_prueba ? h('span', { class: 'etiqueta et-neutro opinion-prueba', text: 'Prueba' }) : null),
      h('p', { class: 'opinion-texto' + (o.comentario ? '' : ' sin'), text: o.comentario || 'Sin comentario' }),
      h('p', { class: 'opinion-quien' },
        h('span', { class: nombre ? 'opinion-nombre' : 'opinion-nombre sin', text: nombre || 'Sin nombre' }),
        h('span', { class: 'opinion-cuando', title: fecha(o.creado, true), text: haceCuanto(o.creado) })),
      meta ? h('p', { class: 'opinion-meta', text: meta }) : null);
  }
  function nombreEstadoReporte(e) { return (ESTADOS_REPORTE.filter(function (x) { return x[0] === e; })[0] || [0, bonito(e)])[1]; }
  function pildoraReporte(e) { return etiqueta(nombreEstadoReporte(e), e === 'abierto' ? 'rojo' : (e === 'resuelto' ? 'verde' : 'oro')); }
  /* Reportes de alguien que todavía no había entrado: persona.id y persona.nombre vienen nulos. */
  function sinSesion(r) { return !r.persona || (!r.persona.id && !r.persona.nombre); }
  var ORIGENES = { error: 'Error de la app', persona: 'Lo escribió la persona' };
  function origenDe(r) { return ORIGENES[r.origen] ? h('span', { class: 'origen origen-' + r.origen, text: ORIGENES[r.origen] }) : null; }
  /* Lo que se lee de un reporte: lo que escribió la persona. Si lo mandó la app sola (sin texto propio), la línea
     «mensaje:» de su detalle, o la primera, que es la que dice qué falló. */
  function loQueDice(r) {
    var t = r.texto || '';
    if (r.origen !== 'error' || (t && t !== '(antes de entrar)')) { return t; }
    var lineas = String(r.detalle || '').split('\n').map(function (x) { return x.trim(); }).filter(Boolean);
    var m = lineas.filter(function (x) { return /^mensaje:/i.test(x); })[0];
    var d = (m ? m.replace(/^mensaje:\s*/i, '') : lineas[0]) || t;
    return d.length > 140 ? d.slice(0, 139) + '…' : d;
  }
  function quienReporta(r, clase) {
    if (sinSesion(r)) {
      return h('span', { class: clase + ' sin-sesion' }, h('span', { class: 'sin-sesion-nombre', text: 'Sin sesión' }),
        h('span', { class: 'sin-sesion-linea', text: 'antes de entrar' }), origenDe(r));
    }
    return h('span', { class: clase }, h('span', { class: 'reporte-persona-nombre', text: r.persona.nombre || 'Sin nombre' }), origenDe(r));
  }
  /* Detalle técnico: letra fija, respeta los saltos de línea, siempre como texto. Abierto si es corto. */
  function detalleTecnico(d) {
    var t = d === null || d === undefined ? '' : String(d);
    if (!t.trim()) { return null; }
    var corto = t.length <= 400 && t.split('\n').length <= 6;
    return h('details', { class: 'reporte-detalle', open: corto }, h('summary', { text: 'Detalle técnico' }), h('pre', { text: t }));
  }
  function fichaReporte(r, editar, recargar, verFicha) {
    var anonimo = sinSesion(r);
    var nombre = anonimo ? 'Sin sesión' : (r.persona.nombre || 'Sin nombre');
    var puedeVer = !anonimo && r.persona.id && nivelDe('personas') >= 1;
    var botonFicha = puedeVer ? h('button', { type: 'button', class: 'btn btn-secundario btn-alto', on: { click: verFicha } }, icono('persona', 18), 'Ver su ficha') : null;
    var art = h('article', { class: 'ficha ficha-sombra reporte-ficha', 'aria-label': 'Reporte elegido' },
      h('p', { class: 'kicker', text: 'Reporte' }),
      h('div', { class: 'reporte-quien' },
        anonimo ? h('span', { class: 'avatar avatar-neutro', 'aria-hidden': 'true' }, icono('persona', 22))
          : h('span', { class: 'avatar avatar-oro', 'aria-hidden': 'true', text: iniciales(nombre) }),
        h('div', { class: 'ficha-cab-texto' }, h('p', { class: 'reporte-nombre' }, nombre),
          h('p', { class: 'reporte-cuando' }, anonimo ? 'antes de entrar · ' : '', fecha(r.creado, true), r.de_prueba ? ' · de prueba' : ''))),
      origenDe(r) ? h('p', { class: 'reporte-origen' }, origenDe(r)) : null,
      h('p', { class: 'reporte-texto', text: loQueDice(r) }),
      detalleTecnico(r.detalle),
      h('p', { class: 'reporte-donde', text: 'Pantalla: ' + (r.pantalla ? bonito(r.pantalla) : '—') + ' · Versión ' + (r.version || '—') }));
    if (!editar) {
      art.appendChild(h('p', { class: 'rotulo', text: 'Estado' }));
      art.appendChild(h('div', { class: 'estado-solo' }, pildoraReporte(r.estado)));
      if (r.nota_interna) {
        art.appendChild(h('p', { class: 'rotulo' }, 'Nota interna ', h('span', { text: '(solo la ve el equipo)' })));
        art.appendChild(h('p', { class: 'nota-interna', text: r.nota_interna }));
      }
      if (botonFicha) { art.appendChild(h('div', { class: 'reporte-botones' }, botonFicha)); }
      return art;
    }
    /* El select es el control real (teclado y lector); las tres opciones de la vista solo lo manejan con el ratón o el dedo. */
    var idSel = 'rep-estado-' + r.id, idNota = 'rep-nota-' + r.id;
    var sel = h('select', { id: idSel, class: 'oculto-visual', 'aria-label': 'Nuevo estado' }, ESTADOS_REPORTE.map(function (e) { return h('option', { value: e[0], text: e[1] }); }));
    sel.value = r.estado;
    var segmento = h('div', { class: 'segmento', 'aria-hidden': 'true' });
    function marcarSegmento() {
      Array.prototype.forEach.call(segmento.children, function (b) { b.setAttribute('aria-pressed', b.getAttribute('data-valor') === sel.value ? 'true' : 'false'); });
    }
    ESTADOS_REPORTE.forEach(function (e) {
      segmento.appendChild(h('button', { type: 'button', tabindex: '-1', 'data-valor': e[0], text: e[1], on: { click: function () { sel.value = e[0]; marcarSegmento(); } } }));
    });
    sel.addEventListener('change', marcarSegmento);
    marcarSegmento();
    var nota = h('textarea', { id: idNota, 'aria-label': 'Nota interna', maxlength: 2000, rows: 3 }); nota.value = r.nota_interna || '';
    var b = h('button', { type: 'submit', class: 'btn btn-principal btn-alto', text: 'Guardar' });
    var f = h('form', { on: { submit: function (ev) {
      ev.preventDefault(); b.disabled = true;
      rpc('admin_reporte_marcar', { p_id: r.id, p_estado: sel.value, p_nota: nota.value.trim() || null })
        .then(function () { aviso('Listo. Reporte actualizado.'); recargar(); })
        .catch(function (e) { errorEn(null, e); b.disabled = false; });
    } } },
      h('label', { class: 'rotulo', for: idSel, text: 'Estado' }), sel, segmento,
      h('label', { class: 'rotulo', for: idNota }, 'Nota interna ', h('span', { text: '(solo la ve el equipo)' })), nota,
      h('div', { class: 'reporte-botones' }, b, botonFicha));
    art.appendChild(f);
    return art;
  }

  /* ---------- Bitácora y versiones ---------- */
  RENDER.bitacora = function (c, vivo) {
    var tab = 'bitacora';
    function pintar() {
      if (!vivo()) { return; }
      vaciar(c);
      c.appendChild(pestanas([['bitacora', 'Bitácora'], ['versiones', 'Versiones']], tab, function (t) { tab = t; pintar(); }));
      var zona = h('div'); c.appendChild(zona);
      if (tab === 'bitacora') {
        zona.appendChild(h('p', { class: 'sub', text: 'Quién hizo qué. Solo se puede añadir; nadie puede borrar ni cambiar lo escrito.' }));
        var z2 = h('div'); zona.appendChild(z2);
        listaPaginada(z2, {
          columnas: ['Fecha', 'Quién', 'Qué hizo', 'Sección'], clase: 't-bitacora',
          vacio: 'Todavía no hay movimientos.',
          pedir: function (d) { return rpc('admin_bitacora', { p_limite: 100, p_desde: d }); },
          fila: function (f) {
            var tieneDatos = f.datos && typeof f.datos === 'object' && Object.keys(f.datos).length;
            return h('div', { class: 'fila' },
              diaYHora(f.cuando),
              celda(f.quien_nombre || 'Alguien', null, 'fila-titulo'),
              h('div', { class: 'celda-principal celda-ancha' }, h('span', { text: ACCIONES[f.accion] || bonito(f.accion) }),
                f.objetivo ? h('span', { class: 'fila-meta', text: f.objetivo }) : null,
                tieneDatos ? h('details', { class: 'det' }, h('summary', { text: 'Ver detalle' }), h('pre', { text: JSON.stringify(f.datos, null, 2) })) : null),
              h('span', { class: 'celda' }, f.seccion ? etiqueta(NOMBRE_SECCION[f.seccion] || bonito(f.seccion), 'neutro') : null));
          }
        });
        return;
      }
      zona.appendChild(h('p', { class: 'cargando', text: 'Cargando…' }));
      rpc('admin_versiones').then(function (d) {
        if (!vivo()) { return; }
        vaciar(zona);
        var lp = (d.publicaciones || []).map(function (p) {
          return h('div', { class: 'fila' }, h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: PIEZAS[p.pieza] || bonito(p.pieza) })),
            celda(p.version, 'Versión', 'celda-num'), celda(String(p.sha || '').slice(0, 7) + ' · ' + fecha(p.cuando, true), null, 'fila-meta celda-num'));
        });
        zona.appendChild(h('div', { class: 'bloque' }, titulo('Publicaciones'), lp.length ? tabla('t-publicaciones', ['Pieza', 'Versión', 'Código y fecha'], lp) : h('p', { class: 'vacio', text: 'Todavía no hay publicaciones anotadas.' })));
        var lm = (d.migraciones || []).map(function (m) {
          return h('div', { class: 'fila' }, h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: m.nombre || '—' })), celda(m.version, 'Versión', 'fila-meta celda-num'));
        });
        zona.appendChild(h('div', { class: 'bloque' }, titulo('Cambios a la base de datos'), lm.length ? tabla('t-migraciones', ['Cambio', 'Versión'], lm) : h('p', { class: 'vacio', text: 'No hay cambios anotados.' })));
      }).catch(function (e) { vaciar(zona); errorEn(zona, e); });
    }
    pintar();
  };

  /* ---------- Accesos ---------- */
  function resumenPermisos(p) {
    return SECCIONES.map(function (s) { return NOMBRE_SECCION[s.id] + ': ' + NIVELES[(p && p[s.id]) | 0]; }).join(' · ');
  }
  RENDER.accesos = function (c, vivo) {
    var editar = !!yo && yo.rol === 'dueno' && nivelDe('accesos') >= 2;
    function pintar() {
      return rpc('admin_accesos').then(function (d) {
        if (!vivo()) { return; }
        vaciar(c);
        var filas = (d.filas || []).map(function (f) {
          return h('div', { class: 'fila' },
            h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), h('span', { class: 'fila-meta', text: f.correo })),
            h('span', { class: 'celda' }, etiqueta((ROLES[f.rol] && ROLES[f.rol].n) || bonito(f.rol), f.rol === 'dueno' ? 'oro' : 'tinta')),
            h('span', { class: 'celda permisos celda-ancha', text: resumenPermisos(f.permisos) }),
            celda(fecha(f.desde), 'Desde'),
            editar ? h('span', { class: 'celda celda-fin' }, h('button', { type: 'button', class: 'btn btn-peligro btn-chico', text: 'Quitar acceso', on: { click: function () {
              confirmar('Quitar acceso', 'Se le quitará a ' + (f.nombre || f.correo) + ' la entrada al back office. Queda anotado en la bitácora.', 'Quitar acceso', true).then(function (si) {
                if (!si) { return; }
                rpc('admin_acceso_quitar', { p_persona: f.persona_id }).then(function () { aviso('Listo. Acceso quitado.'); pintar(); })
                  .catch(function (e) { errorEn(null, e); });
              });
            } } })) : h('span'));
        });
        c.appendChild(h('div', { class: 'bloque' }, titulo('Quién tiene acceso hoy'),
          filas.length ? tabla('t-accesos', ['Persona', 'Rol', 'Qué puede hacer', 'Desde', ''], filas) : h('p', { class: 'vacio', text: 'Todavía no hay accesos.' })));
        if (editar) { c.appendChild(formAlta(pintar)); }
      }).catch(function (e) { vaciar(c); errorEn(c, e); });
    }
    return pintar();
  };
  function formAlta(recargar) {
    var correo = h('input', { type: 'email', autocomplete: 'off', inputmode: 'email', required: true });
    var rol = h('select', { 'aria-label': 'Rol' }, Object.keys(ROLES).map(function (k) { return h('option', { value: k, text: ROLES[k].n }); }));
    rol.value = 'vista';
    var ayuda = h('p', { class: 'ayuda' });
    var matriz = h('div', { class: 'matriz' });
    var selects = {};
    SECCIONES.forEach(function (s) {
      var sel = h('select', { id: 'nivel-' + s.id, 'aria-label': NOMBRE_SECCION[s.id] }, (s.id === 'accesos' ? [0, 1] : [0, 1, 2]).map(function (n) { return h('option', { value: n, text: NIVELES[n] }); }));
      selects[s.id] = sel;
      matriz.appendChild(h('label', { for: 'nivel-' + s.id, text: s.titulo })); matriz.appendChild(sel);
    });
    function actualizar() {
      var r = ROLES[rol.value];
      mostrarEl(matriz, rol.value === 'a_medida');
      if (r.p) { ayuda.textContent = resumenPermisos(r.p); }
      else { ayuda.textContent = 'Elige qué puede hacer en cada sección.'; }
    }
    rol.addEventListener('change', actualizar);
    var err = h('p', { class: 'error', role: 'alert', hidden: true });
    var b = h('button', { type: 'submit', class: 'btn btn-principal', text: 'Dar acceso' });
    var f = h('form', { novalidate: true, on: { submit: function (ev) {
      ev.preventDefault(); err.hidden = true;
      var c = correo.value.trim();
      if (!c || c.indexOf('@') < 1) { err.textContent = 'Escribe el correo completo de la persona.'; err.hidden = false; return; }
      var args = { p_correo: c, p_rol: rol.value };
      if (rol.value === 'a_medida') { var p = {}; SECCIONES.forEach(function (s) { p[s.id] = +selects[s.id].value; }); args.p_permisos = p; }
      confirmar('Dar acceso', 'Se le dará a ' + c + ' el rol «' + ROLES[rol.value].n + '». Ya debe tener cuenta en MiSan. Queda anotado en la bitácora.', 'Dar acceso').then(function (si) {
        if (!si) { return; }
        b.disabled = true;
        rpc('admin_acceso_poner', args).then(function () { aviso('Listo. Acceso dado.'); recargar(); })
          .catch(function (e) {
            b.disabled = false;
            if (e.codigo === 'no_encontrado') { err.textContent = 'No hay ninguna cuenta con ese correo. La persona tiene que entrar primero a MiSan.'; err.hidden = false; }
            else if (e.codigo === 'rol_invalido') { err.textContent = MENSAJES.rol_invalido; err.hidden = false; }
            else { errorEn(null, e); }
          });
      });
    } } },
      h('label', { class: 'campo' }, h('span', { text: 'Correo de la persona' }), correo),
      h('label', { class: 'campo' }, h('span', { text: 'Rol' }), rol), ayuda, matriz, err, b);
    actualizar();
    return h('div', { class: 'ficha alta' }, h('h3', { text: 'Dar acceso a alguien' }), f);
  }

  /* ---------- Arranque ---------- */
  function arrancar() {
    document.querySelector('.marca-logo').appendChild(logoMarca());
    agregar(vaciar(document.querySelector('.marca-nombre')), logoPalabra());
    $('salir').insertBefore(icono('salir', 20), $('salir').firstChild);
    enlazarEntrada();
    ['pointerdown', 'keydown', 'touchstart', 'scroll'].forEach(function (ev) {
      document.addEventListener(ev, function () { if (yo) { tocar(); } }, { passive: true, capture: true });
    });
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'visible' && yo && marcaVencida()) { cerrarSesion(MSG_INACTIVO); }
    });
    window.addEventListener('hashchange', function () {
      var id = (location.hash || '').replace('#', '');
      if (yo && nivelDe(id) >= 1) { mostrar(id); }
    });
    return fetch('./config.json', { cache: 'no-store' }).then(function (r) { if (!r.ok) { throw new Error('config'); } return r.json(); }).then(function (j) {
      cfg = j;
      pintarEntorno(false);
      try {
        Object.keys(window.localStorage).filter(function (k) { return k.indexOf('sb-') === 0; }).forEach(function (k) { window.localStorage.removeItem(k); });
      } catch (e) { /* restos de la versión anterior: si no se puede, no pasa nada */ }
      sb = window.supabase.createClient(location.origin, cfg.anon, { auth: { storage: window.sessionStorage, persistSession: true, autoRefreshToken: true, detectSessionInUrl: false } });
      return sb.auth.getSession();
    }).then(function (r) {
      if (r.data && r.data.session) { return marcaVencida() ? cerrarSesion(MSG_INACTIVO) : trasSesion(); }
      irA('v-correo');
    }, function () {
      mostrarEl($('cargando'), true);
      $('cargando').textContent = 'No se pudo cargar la configuración de esta página. Avisa a quien la instaló.';
    });
  }
  arrancar();
})();
