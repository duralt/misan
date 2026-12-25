/* Back office de MiSan. Sin framework. Todo dato se pinta con textContent / nodos de texto. */
(function () {
  'use strict';

  var SECCIONES = [
    { id: 'resumen', titulo: 'Resumen' },
    { id: 'personas', titulo: 'Personas y sanes' },
    { id: 'avisos', titulo: 'Avisos' },
    { id: 'reportes', titulo: 'Reportes' },
    { id: 'errores', titulo: 'Errores de la app' },
    { id: 'visitas', titulo: 'Visitas' },
    { id: 'bitacora', titulo: 'Bitácora y versiones' },
    { id: 'accesos', titulo: '¿Quién entra?' }
  ];
  var NOMBRE_SECCION = { resumen: 'Resumen', personas: 'Personas', avisos: 'Avisos', reportes: 'Reportes', errores: 'Errores', visitas: 'Visitas', bitacora: 'Bitácora', accesos: 'Accesos' };
  /* En el teléfono caben cuatro secciones en la barra de abajo; el resto va detrás de «Más». */
  var EN_MAS = { errores: true, visitas: true, bitacora: true, accesos: true };
  /* Estas secciones no tienen permiso propio en la base: se ven con el de otra. Ajustar si admin_errores_app o admin_visitas exigen otra sección. */
  var PERMISO_DE = { errores: 'reportes', visitas: 'resumen' };
  var CON_PERMISO = SECCIONES.filter(function (s) { return !PERMISO_DE[s.id]; });
  var NIVELES = { 0: 'Sin acceso', 1: 'Solo vista', 2: 'Control' };
  var ROLES = {
    dueno: { n: 'Dueño', p: { resumen: 2, personas: 2, avisos: 2, reportes: 2, bitacora: 2, accesos: 2 } },
    administrador: { n: 'Administrador', p: { resumen: 2, personas: 2, avisos: 2, reportes: 2, bitacora: 1, accesos: 0 } },
    soporte: { n: 'Soporte', p: { resumen: 1, personas: 1, avisos: 0, reportes: 2, bitacora: 0, accesos: 0 } },
    vista: { n: 'Solo vista', p: { resumen: 1, personas: 1, avisos: 1, reportes: 1, bitacora: 1, accesos: 0 } },
    a_medida: { n: 'A la medida', p: null }
  };
  var ESTADOS_REPORTE = [['abierto', 'Abierto'], ['visto', 'Visto'], ['resuelto', 'Resuelto'], ['descartado', 'Descartado']];
  var PIEZAS = { app: 'App', portada: 'Portada', admin: 'Back office', base: 'Base de datos', avisos: 'Avisos' };
  var SUBTITULOS = {
    personas: 'Quién usa MiSan y en qué sanes está.',
    avisos: 'Lo que MiSan le manda a la gente, canal por canal.',
    reportes: 'Lo que la gente escribe desde «Reportar un problema» y los errores que manda la app.',
    bitacora: 'Quién hizo qué en este panel, y qué está publicado.',
    accesos: 'Quién puede entrar a este panel y qué puede hacer en cada sección.',
    errores: 'Fallos que la app manda sola. Toca uno para ver la pila.',
    visitas: 'Cuánto se visitan la portada y la app.'
  };
  /* Estados de san: [en plural para el resumen, en singular] y el tono de su tramo en la barra */
  var ESTADOS_SAN = {
    activo: ['En marcha', 'En marcha', 'tinta'], formando: ['Se están armando', 'Se está armando', 'oro'],
    en_formacion: ['Se están armando', 'Se está armando', 'oro'], terminado: ['Terminados', 'Terminado', 'neutro'],
    cerrado: ['Cerrados', 'Cerrado', 'neutro'], cancelado: ['Cancelados', 'Cancelado', 'neutro']
  };
  var MENSAJES = {
    sin_acceso: 'No tienes permiso para esto. Pídele a quien maneja los accesos que te lo dé.',
    falta_segundo_paso: 'Falta el segundo paso. Confirma con el código de tu aplicación.',
    no_encontrado: 'Eso ya no existe. Puede que alguien lo haya quitado.',
    ultimo_dueno: 'No se puede: tiene que quedar al menos un dueño.',
    rol_invalido: 'Ese rol no es válido. Elige uno de la lista.',
    sesion: 'Tu sesión venció. Entra de nuevo.',
    dato_invalido: 'Ese valor no sirve.',
    no_disponible: 'Todavía no disponible en este servidor.',
    otro: 'No se pudo completar. Intenta de nuevo en un momento.'
  };
  var INACTIVIDAD_MS = 30 * 60 * 1000;
  var AVISO_CIERRE_MS = 60 * 1000;
  var REFRESCO_MS = 5 * 60 * 1000;
  var MARCA = 'misan_admin_actividad';
  var MSG_INACTIVO = 'Cerramos tu sesión porque pasaron 30 minutos sin usar el panel.';
  var ultimaMarca = 0;

  var sb = null;
  var cfg = { entorno: 'pruebas', anon: '' };
  var yo = null;
  var miId = null;
  var gen = 0;
  var tIdle = null;
  var tIdleAviso = null;
  var tAviso = null;
  var conPrueba = false;       /* un solo interruptor para Reportes y Opiniones */
  var avisoCierre = false;     /* el aviso que está a la vista es el de «se cierra tu sesión» */
  var cargadoEn = 0;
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
  /* «a. m.» y «p. m.» con espacio de no separación: no se parten en dos líneas */
  function nb(t) { return String(t).replace(/\s*([ap])\.\s*m\./gi, '\u00a0$1.\u00a0m.'); }
  function fecha(iso, conHora) {
    if (!iso) { return '—'; }
    var d = new Date(iso);
    if (isNaN(d)) { return '—'; }
    var o = { day: 'numeric', month: 'short', year: 'numeric' };
    if (conHora) { o.hour = 'numeric'; o.minute = '2-digit'; }
    return nb(d.toLocaleString('es-DO', o).replace(/ de (\d{4})/, ' $1'));
  }
  function fechaDia(s) {
    if (!s) { return '—'; }
    var p = String(s).slice(0, 10).split('-');
    if (p.length !== 3) { return String(s); }
    return new Date(+p[0], +p[1] - 1, +p[2]).toLocaleDateString('es-DO', { day: 'numeric', month: 'short', year: 'numeric' }).replace(/ de (\d{4})/, ' $1');
  }
  function num(n) { return (n === null || n === undefined) ? '—' : Number(n).toLocaleString('es-DO'); }
  /* Sin moneda, pesos. La moneda solo la traen los sanes; lo demás (precios, MiSan Plus) es en pesos. */
  function dinero(n, moneda) { return (n === null || n === undefined) ? '—' : (moneda === 'USD' ? 'US$' : 'RD$') + Number(n).toLocaleString('es-DO'); }
  function bonito(t) { t = String(t == null ? '' : t).replace(/_/g, ' '); return t.charAt(0).toUpperCase() + t.slice(1); }
  /* Etiqueta pequeña. Solo para lo que pide acción («falla») o lo que conviene mirar («oro»); el resto va como texto simple. */
  function etiqueta(texto, tono) {
    return h('span', { class: 'etiqueta et-' + (tono || 'neutro') }, tono === 'falla' ? icono('alerta', 14) : null, texto);
  }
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
    return isNaN(d) ? '' : nb(d.toLocaleTimeString('es-DO', { hour: 'numeric', minute: '2-digit' }));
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
  function nombreEstadoSan(e, plural) {
    var x = ESTADOS_SAN[e];
    return x ? (plural ? x[0] : x[1]) : bonito(e);
  }
  function tonoEstadoSan(e) { return (ESTADOS_SAN[e] || [0, 0, 'neutro'])[2]; }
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
  /* «menos de un día», «1 día», «3 días» */
  function edadEnDias(iso) {
    var d = new Date(iso);
    if (!iso || isNaN(d)) { return ''; }
    var dias = Math.floor((Date.now() - d.getTime()) / 86400000);
    return dias < 1 ? 'menos de un día' : (dias === 1 ? '1 día' : dias + ' días');
  }
  /* Los nombres de las versiones de la base son la fecha del cambio (AAAAMMDDhhmmss): se leen como fecha. */
  function versionLegible(v) {
    var m = /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})\d{2}$/.exec(String(v || ''));
    if (!m) { return String(v == null ? '—' : v); }
    var d = new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5]);
    return 'Cambio del ' + diaCorto(d.toISOString()) + ', ' + hora(d.toISOString());
  }
  function codigoCorto(sha) { return String(sha || '').slice(0, 7); }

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
    listo: [P('m5 12.5 4.5 4.5L19 7.5')],
    quitar: [P('M6.5 6.5l11 11M17.5 6.5l-11 11')],
    alerta: [P('M12 4.5 21 19.5H3z'), P('M12 10v4.2M12 16.8h.01')],
    errores: [C(12, 12, 8), P('M12 7.8v5M12 16.2h.01')],
    visitas: [P('M4 19.5h16'), P('M7 16v-4M12 16V6.5M17 16V9.5')],
    mas: [C(5.5, 12, 1.4), C(12, 12, 1.4), C(18.5, 12, 1.4)],
    cerrar: [P('M6.5 6.5l11 11M17.5 6.5l-11 11')]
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
  function nombreRol(r) { return (ROLES[r] && ROLES[r].n) || bonito(r); }
  function nivelDe(s) { return (yo && yo.permisos && yo.permisos[PERMISO_DE[s] || s]) | 0; }
  function mostrarEl(e, v) { e.hidden = !v; }

  /* Aviso flotante. Lo bueno se va solo; un error se queda hasta que se cierra (y se anuncia como alerta).
     «accion» = { texto, alPulsar }: por ejemplo «Deshacer» (8 segundos). */
  function ocultarAviso() { clearTimeout(tAviso); $('aviso').hidden = true; avisoCierre = false; }
  function aviso(texto, malo, accion) {
    var a = $('aviso');
    vaciar(a);
    a.className = 'aviso' + (malo ? ' aviso-error' : '');
    a.setAttribute('role', malo ? 'alert' : 'status');
    a.appendChild(h('span', { class: 'aviso-texto', text: texto }));
    if (accion) {
      a.appendChild(h('button', { type: 'button', class: 'aviso-accion', text: accion.texto, on: { click: function () { ocultarAviso(); accion.alPulsar(); } } }));
    }
    if (malo || accion) {
      a.appendChild(h('button', { type: 'button', class: 'aviso-cerrar', 'aria-label': 'Cerrar aviso', on: { click: ocultarAviso } }, icono('cerrar', 18)));
    }
    a.hidden = false;
    avisoCierre = false;
    clearTimeout(tAviso);
    if (!malo) { tAviso = setTimeout(ocultarAviso, accion ? 8000 : 5000); }
  }

  /* Una sola forma de confirmar: en línea, junto al botón que se tocó (como la pausa de WhatsApp).
     opt.no = texto del botón de salir; opt.reemplaza = esconde el botón mientras se pregunta. */
  var confirmaAbierta = null;
  function confirmar(titulo, texto, boton, peligro, ancla, opt) {
    opt = opt || {};
    if (confirmaAbierta) { confirmaAbierta(false); }
    return new Promise(function (resolver) {
      var no = h('button', { type: 'button', class: 'btn btn-secundario confirma-no', text: opt.no || 'Cancelar' });
      var si = h('button', { type: 'button', class: 'btn confirma-si ' + (peligro ? 'btn-peligro' : 'btn-principal') }, peligro ? icono('quitar', 18) : null, boton || 'Confirmar');
      var caja = h('div', { class: 'confirma' + (peligro ? ' confirma-peligro' : ''), role: 'alertdialog', 'aria-label': titulo },
        h('p', null, h('strong', { text: titulo + '. ' }), texto), h('div', { class: 'confirma-botones' }, no, si));
      function fin(v) {
        confirmaAbierta = null;
        if (caja.parentNode) { caja.parentNode.removeChild(caja); }
        if (opt.reemplaza && ancla) { ancla.hidden = false; }
        resolver(v);
      }
      confirmaAbierta = fin;
      si.addEventListener('click', function () { fin(true); });
      no.addEventListener('click', function () { fin(false); });
      caja.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') { fin(false); } });
      if (ancla && ancla.parentNode) {
        ancla.parentNode.insertBefore(caja, ancla.nextSibling);
        if (opt.reemplaza) { ancla.hidden = true; }
      } else {
        $('panel').insertBefore(caja, $('panel').firstChild);
      }
      no.focus();
    });
  }

  /* ---------- Errores y llamadas ---------- */
  function Fallo(codigo, mensaje) { this.codigo = codigo; this.mensaje = mensaje || MENSAJES[codigo] || MENSAJES.otro; }
  function traducir(e, estado) {
    /* La función todavía no existe en el servidor. */
    if (estado === 404 || (e && (e.code === 'PGRST202' || e.code === '42883'))) { return new Fallo('no_disponible'); }
    var texto = [e && e.message, e && e.details, e && e.hint].join(' ');
    var codigos = ['falta_segundo_paso', 'sin_acceso', 'no_encontrado', 'ultimo_dueno', 'rol_invalido', 'dato_invalido'];
    for (var i = 0; i < codigos.length; i++) { if (texto.indexOf(codigos[i]) !== -1) { return new Fallo(codigos[i]); } }
    if (e && (e.status === 401 || /jwt|expired|not authenticated/i.test(texto))) { return new Fallo('sesion'); }
    return new Fallo('otro');
  }
  function rpc(fn, args) {
    return sb.rpc(fn, args || {}).then(function (r) {
      if (r.error) { throw traducir(r.error, r.status); }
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
    if (!app) { ocultarAviso(); document.title = 'MiSan · Back office'; }
    if (id === 'v-app') { tocar(); }
    else if (id === 'v-correo') { clearTimeout(tIdle); clearTimeout(tIdleAviso); }
    else { marcar(true); }
    var foco = { 'v-correo': 'in-correo', 'v-codigo': 'in-codigo', 'v-mfa-alta': 'in-mfa-alta', 'v-mfa-codigo': 'in-mfa-codigo' }[id];
    CAMPOS_CODIGO.forEach(function (k) { pintarCodigo($(k)); });
    if (foco) { $(foco).focus(); }
  }
  var CAMPOS_CODIGO = ['in-codigo', 'in-mfa-alta', 'in-mfa-codigo'];
  var ERROR_DE = { 'codigo-error': 'in-codigo', 'mfa-alta-error': 'in-mfa-alta', 'mfa-codigo-error': 'in-mfa-codigo' };
  function msg(id, texto) {
    var e = $(id); e.textContent = texto || ''; mostrarEl(e, !!texto);
    if (ERROR_DE[id]) { var c = $(ERROR_DE[id]); if (texto) { c.setAttribute('aria-invalid', 'true'); } else { c.removeAttribute('aria-invalid'); } }
  }

  /* Campos de código: el input real sigue ahí (teclado, pegar, autorrelleno); las casillas son solo dibujo. */
  /* El código del correo puede ser de 6 u 8 cifras; el del segundo paso (aplicación de autenticación) es de 6. */
  var LARGOS_CORREO = [6, 8];
  var verificandoCorreo = false;
  function largosDe(inp) { return inp.id === 'in-codigo' ? LARGOS_CORREO : [6]; }
  function largoValido(inp, n) { return largosDe(inp).indexOf(n) >= 0; }
  /* click() sobre un botón apagado no hace nada: así no se envía dos veces. */
  function enviarCodigoCorreo() { $('f-codigo').querySelector('button[type="submit"]').click(); }
  function pintarCodigo(inp) {
    var largos = largosDe(inp), maximo = largos[largos.length - 1];
    var v = inp.value, cas = inp.parentNode.querySelector('.codigo-casillas');
    while (cas.firstChild) { cas.removeChild(cas.firstChild); }
    for (var i = 0; i < maximo; i++) {
      var c = document.createElement('i');
      if (i < v.length) { c.textContent = v.charAt(i); } else { c.className = 'vacia' + (i === v.length ? ' toca' : ''); }
      cas.appendChild(c);
    }
    var b = document.querySelector('.codigo-pegar[data-para="' + inp.id + '"]');
    if (b) { b.hidden = v.length >= 6; }
    inp.setAttribute('data-previo', v);
    if (inp.id === 'in-codigo') {
      inp.form.querySelector('button[type="submit"]').disabled = verificandoCorreo || !largoValido(inp, v.length);
    }
  }
  function enlazarCodigos() {
    CAMPOS_CODIGO.forEach(function (k) {
      var inp = $(k), err = inp.closest('form').querySelector('.error').id;
      var correo = k === 'in-codigo', maximo = largosDe(inp)[largosDe(inp).length - 1];
      inp.addEventListener('input', function (ev) {
        var antes = inp.getAttribute('data-previo');
        var l = inp.value.replace(/\D/g, '').slice(0, maximo);
        if (l !== inp.value) { inp.value = l; }
        inp.removeAttribute('aria-invalid');
        pintarCodigo(inp);
        /* Se envía solo al completar las 8, o si el teclado rellena el código entero de una vez. */
        var relleno = ev.inputType === 'insertReplacementText' || ev.inputType === 'insertFromPaste';
        if (correo && l !== antes && (l.length === maximo || (relleno && largoValido(inp, l.length)))) { enviarCodigoCorreo(); }
      });
      if (correo) {
        inp.addEventListener('paste', function (ev) {
          var d = String((ev.clipboardData && ev.clipboardData.getData('text')) || '').replace(/\D/g, '');
          if (!largoValido(inp, d.length)) { return; }
          ev.preventDefault();
          inp.value = d; inp.removeAttribute('aria-invalid'); pintarCodigo(inp); enviarCodigoCorreo();
        });
      }
      document.querySelector('.codigo-pegar[data-para="' + k + '"]').addEventListener('click', function () {
        var leer = navigator.clipboard && navigator.clipboard.readText ? navigator.clipboard.readText() : Promise.reject();
        leer.then(function (t) {
          var d = String(t || '').replace(/\D/g, '');
          if (!largoValido(inp, d.length)) { msg(err, 'No hay un código copiado.'); inp.focus(); return; }
          msg(err, ''); inp.value = d; pintarCodigo(inp); inp.focus();
          if (correo) { enviarCodigoCorreo(); }
        }, function () { msg(err, 'No pude leer lo copiado. Pégalo con el teclado.'); inp.focus(); });
      });
      pintarCodigo(inp);
    });
  }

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

  /* «Enviarme otro código»: se puede pedir otro cada 60 segundos. */
  var tReenvio = null;
  function esperaReenvio(seg) {
    var b = $('codigo-reenviar');
    clearInterval(tReenvio);
    function pintar() {
      b.disabled = seg > 0;
      b.textContent = seg > 0 ? 'Enviarme otro código (' + seg + ' s)' : 'Enviarme otro código';
    }
    pintar();
    if (seg <= 0) { return; }
    tReenvio = setInterval(function () { seg--; pintar(); if (seg <= 0) { clearInterval(tReenvio); } }, 1000);
  }

  function enlazarEntrada() {
    enlazarCodigos();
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
        esperaReenvio(60);
        irA('v-codigo');
      }, function (e) { msg('correo-error', e.mensaje || MENSAJES.otro); }).then(function () { b.disabled = false; });
    });
    $('codigo-reenviar').addEventListener('click', function () {
      msg('codigo-error', '');
      esperaReenvio(60);
      pedirCodigo(correoActual).then(function () { aviso('Listo. Te enviamos otro código.'); },
        function (e) { msg('codigo-error', e.mensaje || MENSAJES.otro); });
    });
    $('f-codigo').addEventListener('submit', function (ev) {
      ev.preventDefault();
      var t = $('in-codigo').value.replace(/\s+/g, '');
      msg('codigo-error', '');
      if (!t) { msg('codigo-error', 'Escribe el código que te llegó.'); return; }
      var b = ev.target.querySelector('button[type="submit"]'); b.disabled = true; verificandoCorreo = true;
      sb.auth.verifyOtp({ email: correoActual, token: t, type: 'email' }).then(function (r) {
        if (r.error) { msg('codigo-error', 'El código no es correcto o ya venció. Pide otro con el botón «Enviarme otro código».'); return; }
        return trasSesion();
      }, function () { msg('codigo-error', 'No hay conexión con el servidor. Revisa tu internet.'); })
        .then(function () { verificandoCorreo = false; pintarCodigo($('in-codigo')); });
    });
    $('codigo-otro').addEventListener('click', function () { clearInterval(tReenvio); irA('v-correo'); });
    $('f-mfa-alta').addEventListener('submit', function (ev) { ev.preventDefault(); verificarSegundoPaso('mfa-alta-error', 'in-mfa-alta', ev.target); });
    $('f-mfa-codigo').addEventListener('submit', function (ev) { ev.preventDefault(); verificarSegundoPaso('mfa-codigo-error', 'in-mfa-codigo', ev.target); });
    $('salir').addEventListener('click', function () { cerrarSesion(''); });
  }

  var factorId = null;
  function guardarMiId() {
    return sb.auth.getSession().then(function (r) {
      miId = (r.data && r.data.session && r.data.session.user && r.data.session.user.id) || null;
    }, function () { miId = null; });
  }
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
      return guardarMiId().then(entrarApp);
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
        return guardarMiId().then(entrarApp);
      });
    }).catch(function (e) { msg(idError, (e && e.mensaje) || MENSAJES.otro); })
      .then(function () { b.disabled = false; });
  }

  function cerrarSesion(mensaje) {
    clearTimeout(tIdle); clearTimeout(tIdleAviso);
    yo = null; miId = null; gen++;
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
  /* Cada toque o tecla renueva los 30 minutos; un minuto antes de cerrar se avisa y se puede seguir. */
  function tocar() {
    marcar(false);
    if (avisoCierre) { ocultarAviso(); }
    clearTimeout(tIdle); clearTimeout(tIdleAviso);
    tIdleAviso = setTimeout(function () {
      if (!yo) { return; }
      aviso('Tu sesión se cerrará en 1 minuto porque no la estás usando.', false, { texto: 'Seguir aquí', alPulsar: function () { marcar(true); tocar(); } });
      clearTimeout(tAviso);
      avisoCierre = true;
    }, INACTIVIDAD_MS - AVISO_CIERRE_MS);
    tIdle = setTimeout(function () { cerrarSesion(MSG_INACTIVO); }, INACTIVIDAD_MS);
  }


  /* ---------- Aplicación ---------- */
  function entrarApp() {
    agregar(vaciar($('quien')), [h('span', { class: 'avatar', 'aria-hidden': 'true', text: iniciales(yo.nombre) }),
      h('span', { class: 'quien-texto' }, h('span', { class: 'quien-nombre', text: yo.nombre || '' }),
        h('span', { class: 'quien-rol', text: nombreRol(yo.rol) }))]);
    irA('v-app');
    construirMenu(true);
  }
  var abiertosN = 0;
  function construirMenu(navegar) {
    var visibles = SECCIONES.filter(function (s) { return nivelDe(s.id) >= 1; });
    var menu = vaciar($('menu'));
    menu.classList.remove('mas-abierto');
    var hoja = h('div', { class: 'menu-hoja' });
    visibles.forEach(function (s) {
      var b = h('button', { type: 'button', 'data-sec': s.id, on: { click: function () { cerrarMas(); irRuta(s.id); } } }, icono(s.id, 22), h('span', { text: s.titulo }));
      (EN_MAS[s.id] ? hoja : menu).appendChild(b);
    });
    if (hoja.children.length) {
      menu.appendChild(hoja);
      menu.appendChild(h('button', { type: 'button', class: 'menu-mas', 'aria-haspopup': 'true', 'aria-expanded': 'false', on: { click: function () { alternarMas(); } } }, icono('mas', 22), h('span', { text: 'Más' })));
    }
    contarReportesAbiertos();
    if (!visibles.length) {
      vaciar($('panel')).appendChild(h('p', { class: 'vacio', text: 'Tu cuenta todavía no tiene secciones habilitadas. Pídele al dueño que te dé acceso.' }));
      return;
    }
    var r = leerHash();
    var ok = visibles.some(function (s) { return s.id === r.sec; });
    if (navegar || !ok) {
      if (ok) { history.replaceState({ n: 0 }, '', hashDe(r.sec, r.sub)); mostrar(r.sec, r.sub); }
      else { history.replaceState({ n: 0 }, '', hashDe(visibles[0].id, null)); mostrar(visibles[0].id, null); }
    } else { marcarMenu(r.sec); }
  }
  function alternarMas() {
    var m = $('menu'), abre = !m.classList.contains('mas-abierto');
    m.classList.toggle('mas-abierto', abre);
    var b = m.querySelector('.menu-mas'); if (b) { b.setAttribute('aria-expanded', abre ? 'true' : 'false'); }
  }
  function cerrarMas() {
    var m = $('menu'); m.classList.remove('mas-abierto');
    var b = m.querySelector('.menu-mas'); if (b) { b.setAttribute('aria-expanded', 'false'); }
  }
  function marcarMenu(id) {
    Array.prototype.forEach.call($('menu').querySelectorAll('button[data-sec]'), function (b) {
      if (b.getAttribute('data-sec') === id) { b.setAttribute('aria-current', 'page'); } else { b.removeAttribute('aria-current'); }
    });
    var mas = $('menu').querySelector('.menu-mas');
    if (mas) { if (EN_MAS[id]) { mas.setAttribute('aria-current', 'page'); } else { mas.removeAttribute('aria-current'); } }
  }
  function textoMenu(id) { return SECCIONES.filter(function (s) { return s.id === id; })[0].titulo; }
  /* Contador de Reportes en el menú: sale en el aria-label (el texto del botón sigue siendo el título) y en el título de la pestaña. */
  function marcarAbiertos(n) {
    abiertosN = n;
    var b = $('menu').querySelector('button[data-sec=reportes]');
    if (b) {
      if (n > 0) { b.setAttribute('data-cuenta', n > 99 ? '99+' : String(n)); b.setAttribute('aria-label', 'Reportes, ' + n + (n === 1 ? ' abierto' : ' abiertos')); }
      else { b.removeAttribute('data-cuenta'); b.removeAttribute('aria-label'); }
    }
    if (rutaActual) { ponerTitulo(rutaActual.sec); }
  }
  /* Punto en «Avisos» cuando WhatsApp está en pausa */
  function marcarPausa(pausado) {
    var b = $('menu').querySelector('button[data-sec=avisos]');
    if (!b) { return; }
    if (pausado) { b.setAttribute('data-alerta', '1'); b.setAttribute('aria-label', 'Avisos, WhatsApp en pausa'); }
    else { b.removeAttribute('data-alerta'); b.removeAttribute('aria-label'); }
  }
  function contarReportesAbiertos() {
    if (nivelDe('reportes') < 1) { return; }
    rpc('admin_reportes', { p_estado: 'abierto', p_limite: 1, p_desde: 0, p_sin_prueba: true }).then(function (d) { marcarAbiertos((d && d.total) | 0); }, function () {});
  }
  function ponerTitulo(id) {
    document.title = NOMBRE_SECCION[id] ? (NOMBRE_SECCION[id] + (id === 'reportes' && abiertosN > 0 ? ' (' + abiertosN + ')' : '') + ' · MiSan') : 'MiSan · Back office';
  }

  /* ---------- Direcciones e historial (el atrás del celular vuelve de la ficha a la lista) ---------- */
  var RENDER = {};
  var rutaActual = null;
  var claveActual = '';
  function hashDe(sec, sub) {
    var t = sec;
    if (sub) {
      if (sub.t === 'persona' || sub.t === 'san') { t += '/' + sub.t + '/' + encodeURIComponent(sub.id); }
      else if (sub.t === 'reporte') { t += '/' + encodeURIComponent(sub.id); }
      else if (sub.t === 'fallos' || sub.t === 'versiones') { t += '/' + sub.t; }
    }
    return '#' + t;
  }
  function leerHash() {
    var p = (location.hash || '').replace(/^#\/?/, '').split('/').map(function (x) { try { return decodeURIComponent(x); } catch (e) { return x; } });
    var sec = p[0] || '', sub = null;
    if (sec === 'personas' && (p[1] === 'persona' || p[1] === 'san') && p[2]) { sub = { t: p[1], id: p[2] }; }
    else if (sec === 'reportes' && p[1]) { sub = { t: 'reporte', id: p[1] }; }
    else if (sec === 'avisos' && p[1] === 'fallos') { sub = { t: 'fallos' }; }
    else if (sec === 'bitacora' && p[1] === 'versiones') { sub = { t: 'versiones' }; }
    return { sec: sec, sub: sub };
  }
  /* opt.volver = texto del botón «Volver…» de la pantalla a la que se llega; opt.reemplazar = no suma al historial */
  function irRuta(sec, sub, opt) {
    opt = opt || {};
    if (nivelDe(sec) < 1) { return; }
    var destino = hashDe(sec, sub);
    if (location.hash !== destino) {
      var n = (history.state && history.state.n) || 0;
      if (opt.reemplazar) { history.replaceState({ n: n, volver: opt.volver || null }, '', destino); }
      else { history.pushState({ n: n + 1, volver: opt.volver || null }, '', destino); }
    }
    mostrar(sec, sub);
  }
  function atras(sec) {
    if (history.state && history.state.n > 0) { history.back(); } else { irRuta(sec, null, { reemplazar: true }); }
  }
  function textoVolver() { return (history.state && history.state.volver) || 'Volver a la lista'; }
  function alCambiarDireccion() {
    if (!yo) { return; }
    var r = leerHash();
    if (!r.sec || nivelDe(r.sec) < 1) { return; }
    if (hashDe(r.sec, r.sub) === claveActual) { return; }
    mostrar(r.sec, r.sub);
  }

  function esqueleto() {
    return h('div', { class: 'esqueleto', role: 'status', 'aria-busy': 'true' }, h('span', { class: 'oculto-visual', text: 'Cargando…' }),
      h('span', { class: 'esq-linea esq-ancha' }), h('span', { class: 'esq-bloque' }), h('span', { class: 'esq-linea' }), h('span', { class: 'esq-linea esq-corta' }));
  }
  /* «Actualizado 7:02 a. m. · Actualizar» bajo el título de Resumen y de Avisos */
  function marcarActualizado(cab) {
    var viejo = cab.texto.querySelector('.cab-actualizado');
    if (viejo) { cab.texto.removeChild(viejo); }
    cab.texto.appendChild(h('p', { class: 'cab-actualizado' }, 'Actualizado ' + hora(new Date().toISOString()) + ' · ',
      h('button', { type: 'button', class: 'enlace', text: 'Actualizar', on: { click: function () { if (rutaActual) { mostrar(rutaActual.sec, rutaActual.sub); } } } })));
  }

  function mostrar(id, sub) {
    if (nivelDe(id) < 1) { return; }
    gen++;
    var mi = gen;
    sub = sub || null;
    rutaActual = { sec: id, sub: sub };
    claveActual = hashDe(id, sub);
    marcarMenu(id);
    ponerTitulo(id);
    var panel = vaciar($('panel'));
    panel.className = 'panel';
    var tit = textoMenu(id);
    var cab = { acciones: h('div', { class: 'cab-acciones' }) };
    cab.texto = h('div', { class: 'cab-texto' }, id === 'resumen' ? h('p', { class: 'cab-linea', text: hoyLargo() }) : null,
      h('h1', { text: tit }), SUBTITULOS[id] ? h('p', { class: 'cab-sub', text: SUBTITULOS[id] }) : null);
    panel.appendChild(h('header', { class: 'cab' }, cab.texto, cab.acciones));
    var cuerpo = h('div', { class: 'cuerpo' }, esqueleto());
    panel.appendChild(cuerpo);
    window.scrollTo(0, 0);
    panel.focus({ preventScroll: true });
    cargadoEn = Date.now();
    Promise.resolve().then(function () { return RENDER[id](cuerpo, function () { return mi === gen; }, cab, sub); })
      .catch(function (e) { if (mi === gen) { vaciar(cuerpo); errorEn(cuerpo, e); } });
  }

  /* ---------- Piezas de página ---------- */
  /* Título de bloque: Fraunces con raya de tinta debajo; «nota» va a la derecha. */
  function titulo(texto, nota, grande) {
    return h('div', { class: 'titulo' + (grande ? ' titulo-grande' : '') }, h('h2', { text: texto }), nota ? h('span', { class: 'titulo-nota', text: nota }) : null);
  }
  /* Cada celda lleva su rótulo: oculto en computadora (lo lee el lector de pantalla), a la vista en el teléfono. */
  function celda(texto, rotulo, clase) {
    return h('span', { class: 'celda' + (clase ? ' ' + clase : '') }, rotulo ? h('span', { class: 'rot', text: rotulo + (rotulo.slice(-1) === '?' ? ' ' : ': ') }) : null, texto);
  }
  function diaYHora(iso) {
    return h('span', { class: 'dia' }, h('span', { class: 'rot', text: 'Fecha: ' }), h('span', { class: 'dia-fecha', text: diaCorto(iso) }), h('span', { class: 'dia-hora', text: hora(iso) }));
  }
  function chevron() { return h('span', { class: 'fila-chev', 'aria-hidden': 'true' }, icono('adelante', 18)); }
  function tablaCab(columnas, tocable) {
    var cols = columnas.map(function (t) { return h('span', { text: t }); });
    if (tocable) { cols.push(h('span')); }
    return h('div', { class: 'tabla-cab', 'aria-hidden': 'true' }, cols);
  }
  function tabla(clase, columnas, filas, tocable) {
    return h('div', { class: 'tabla ' + clase + (tocable ? ' tabla-tocable' : '') }, tablaCab(columnas, tocable), h('div', { class: 'lista' }, filas));
  }
  function vacioGrande(titulo1, texto, nombreIcono) {
    return h('div', { class: 'vacio-grande' }, icono(nombreIcono || 'listo', 28), h('strong', { text: titulo1 }), texto ? h('span', { text: texto }) : null);
  }
  function minBarras(serie, etiqueta) {
    /* Mini gráfica de 30 días: una barra por día, sin ejes. */
    var max = 0;
    serie.forEach(function (x) { max = Math.max(max, +x.n || 0); });
    var caja = h('span', { class: 'mini-barras', role: 'img', 'aria-label': etiqueta });
    serie.forEach(function (x) {
      var b = h('span', { class: 'mini-dia' });
      b.style.height = Math.max(8, Math.round((+x.n || 0) / max * 100)) + '%';
      caja.appendChild(b);
    });
    return caja;
  }

  /* ---------- Resumen ---------- */
  function hace2h(iso) { return !!iso && (Date.now() - new Date(iso).getTime()) > 2 * 3600 * 1000; }
  RENDER.resumen = function (c, vivo, cab) {
    return rpc('admin_resumen').then(function (d) {
      if (!vivo()) { return; }
      vaciar(c);
      var p = d.pagos || {}, a = d.avisos || {}, s = d.salud || {}, rep = d.reportes || {}, per = d.personas || {};
      marcarPausa(!!a.pausado);
      marcarActualizado(cab);

      /* Servidor: «bien» solo si alguien lo revisó hace poco */
      var vencida = !!s.estado && (s.vencida === true || (s.vencida === undefined && hace2h(s.cuando)));
      var tonoS = !s.estado ? 'nada' : (s.estado === 'falla' ? 'falla' : (s.estado === 'aviso' || vencida ? 'aviso' : 'bien'));
      var textoS = !s.estado ? 'Servidor sin datos' : (vencida ? 'Sin revisar desde ' + haceCuanto(s.cuando).replace(/^hace /, 'hace ') : { bien: 'Servidor bien', aviso: 'Servidor con aviso', falla: 'Servidor con falla' }[s.estado] || 'Servidor sin datos');
      var textoS2 = s.cuando && !vencida ? 'revisado ' + cuando(s.cuando) : (!s.estado ? 'todavía sin revisiones' : '');
      var puedeVersiones = nivelDe('bitacora') >= 1;
      var chip = h(puedeVersiones ? 'button' : 'div', { type: puedeVersiones ? 'button' : null, class: 'salud salud-' + tonoS + (puedeVersiones ? ' salud-boton' : ''),
        on: puedeVersiones ? { click: function () { irRuta('bitacora', { t: 'versiones' }); } } : null },
        h('span', { class: 'salud-icono' }, icono(tonoS === 'bien' || tonoS === 'nada' ? 'servidor' : 'alerta', 20)), h('span', { class: 'salud-estado', text: textoS }),
        textoS2 ? h('span', { class: 'salud-texto', text: textoS2 }) : null);
      vaciar(cab.acciones).appendChild(chip);

      /* Pide tu atención: lo que pide hacer algo. La oscura es la primera que tenga algo; las que están en cero, tranquilas. */
      var items = [];
      if (a.pausado) {
        items.push({ n: 1, estado: true, titulo: 'WhatsApp en pausa', texto: 'Desde ' + cuando(a.pausado_desde) + (a.pausado_por ? ' · por ' + a.pausado_por : '') + '. No sale ningún aviso.',
          icono: 'pausa', ir: 'avisos', reanudar: nivelDe('avisos') >= 2 });
      }
      if (s.estado && (vencida || s.estado === 'falla' || s.estado === 'aviso')) {
        items.push({ n: 1, estado: true, titulo: vencida ? 'Servidor sin revisar' : (s.estado === 'falla' ? 'Servidor con falla' : 'Servidor con aviso'),
          texto: vencida ? 'La última revisión fue ' + haceCuanto(s.cuando) + '.' : 'Revisado ' + cuando(s.cuando) + '.', icono: 'servidor', ir: puedeVersiones ? 'bitacora' : null, sub: { t: 'versiones' } });
      }
      var viejo = rep.mas_viejo ? ' El más viejo lleva ' + edadEnDias(rep.mas_viejo) + '.' : '';
      items.push({ n: rep.abiertos, uno: 'reporte abierto', varios: 'reportes abiertos', texto: 'Esperan que los revises.' + viejo, icono: 'reportes', ir: 'reportes' });
      items.push({ n: a.fallidos_24h, uno: 'aviso fallido', varios: 'avisos fallidos', texto: 'En las últimas 24 horas.', icono: 'avisos', ir: 'avisos', sub: { t: 'fallos' } });
      c.appendChild(titulo('Pide tu atención', null, true));
      var oscura = null;
      items.forEach(function (it) { if (oscura === null && it.n > 0) { oscura = it; } });
      if (!oscura) {
        c.appendChild(h('p', { class: 'nada-pendiente' }, icono('listo', 22), 'Nada pide tu atención ahora.'));
      } else {
        c.appendChild(h('div', { class: 'atenciones' }, items.map(function (it) {
          var va = it.ir && nivelDe(it.ir) >= 1;
          var clase = 'atencion' + (it.estado ? ' atencion-estado' : '') + (it === oscura ? ' atencion-oscura' : '') + (it.n > 0 ? '' : ' atencion-cero');
          var ir = function () { irRuta(it.ir, it.sub || null); };
          var contenido = [
            h('span', { class: 'atencion-iconos' }, icono(it.icono, 22), va && !it.reanudar ? h('span', { class: 'atencion-flecha' }, icono('adelante', 18)) : null),
            it.estado ? h('span', { class: 'atencion-titular', text: it.titulo }) : h('span', { class: 'atencion-cifra', text: num(it.n) }),
            it.estado ? null : h('span', { class: 'atencion-rotulo', text: it.n === 1 ? it.uno : it.varios }),
            h('span', { class: 'atencion-texto', text: it.texto })];
          if (it.reanudar) {
            var rb = h('button', { type: 'button', class: 'btn btn-principal btn-chico atencion-boton', on: { click: function () {
              rb.disabled = true;
              rpc('admin_avisos_guardar', { p_clave: 'wa_pausado', p_valor: 'no' }).then(function () { aviso('Listo. Los envíos de WhatsApp siguen.'); mostrar('resumen'); })
                .catch(function (e) { rb.disabled = false; errorEn(null, e); });
            } } }, icono('seguir', 18), 'Reanudar');
            return h('div', { class: clase }, contenido, h('span', { class: 'atencion-acciones' }, rb,
              va ? h('button', { type: 'button', class: 'btn btn-secundario btn-chico', text: 'Ver Avisos', on: { click: ir } }) : null));
          }
          return h(va ? 'button' : 'div', { type: va ? 'button' : null, class: clase, on: va ? { click: ir } : null }, contenido);
        })));
      }

      /* De un vistazo */
      var estados = Object.keys(d.sanes || {});
      var orden = ['activo', 'formando', 'en_formacion', 'terminado', 'cerrado', 'cancelado'];
      estados.sort(function (x, y) { var i = orden.indexOf(x), j = orden.indexOf(y); return (i < 0 ? 99 : i) - (j < 0 ? 99 : j); });
      var totalSanes = estados.reduce(function (t, k) { return t + (+d.sanes[k] || 0); }, 0);
      function cifra(valor, rotulo, sub, extra) {
        return h('div', { class: 'cifra' }, h('p', { class: 'cifra-valor', text: num(valor) }), h('p', { class: 'cifra-rotulo', text: rotulo }), h('p', { class: 'cifra-sub', text: sub }), extra || null);
      }
      var porDia = Array.isArray(p.confirmados_por_dia) ? p.confirmados_por_dia : [];
      var hayMov = porDia.some(function (x) { return +x.n > 0; });
      c.appendChild(h('div', { class: 'bloque' }, titulo('De un vistazo', null, true),
        h('div', { class: 'vistazo' },
          cifra(per.total, 'Personas', num(per.nuevas_7d) + (per.nuevas_7d === 1 ? ' nueva' : ' nuevas') + ' en 7 días'),
          cifra(d.sanes ? totalSanes : null, 'Sanes', num((d.sanes || {}).activo || 0) + ' en marcha'),
          cifra(p.confirmados_7d, 'Pagos confirmados', 'en 7 días · ' + num(p.confirmados_30d) + ' en 30',
            hayMov ? minBarras(porDia, 'Pagos confirmados por día, últimos 30 días') : null),
          cifra(p.esperando_revision, 'Pagos por revisar', 'Esperan que quien cobra los confirme.'),
          cifra(a.enviados_24h, 'Avisos enviados', 'en 24 h · ' + num(a.pendientes) + ' en cola'))));

      /* Sanes por estado: la barra de una línea con sus tramos y la lista debajo */
      var izq = h('div', { class: 'bloque' }, titulo('Sanes por estado'));
      if (estados.length && totalSanes > 0) {
        var barra = h('div', { class: 'barra-sanes', role: 'img', 'aria-label': estados.map(function (k) { return num(d.sanes[k]) + ' ' + nombreEstadoSan(k, true).toLowerCase(); }).join(', ') });
        var ls = h('ul', { class: 'estados-sanes' });
        estados.forEach(function (k) {
          var tono = tonoEstadoSan(k);
          if (+d.sanes[k] > 0) {
            var tramo = h('span', { class: 'tono-' + tono });
            tramo.style.setProperty('flex-grow', String(+d.sanes[k]));
            barra.appendChild(tramo);
          }
          ls.appendChild(h('li', null, h('span', { class: 'muestra tono-' + tono, 'aria-hidden': 'true' }), h('span', { text: nombreEstadoSan(k, true) }),
            h('span', { class: 'cuantos', text: num(d.sanes[k]) })));
        });
        izq.appendChild(barra); izq.appendChild(ls);
      } else {
        izq.appendChild(h('p', { class: 'vacio', text: 'Todavía no hay sanes.' }));
      }
      var der = h('div', { class: 'bloque' }, titulo('Lo que está en línea'));
      if ((d.versiones || []).length) {
        der.appendChild(h('ul', { class: 'en-linea' }, d.versiones.map(function (v) {
          return h('li', null, h('span', { class: 'pieza', text: PIEZAS[v.pieza] || bonito(v.pieza) }), h('span', { class: 'pieza-version', text: versionLegible(v.version) }),
            h('span', { class: 'pieza-cuando', text: 'código ' + codigoCorto(v.sha) + ' · ' + cuando(v.cuando) }));
        })));
      } else {
        der.appendChild(h('p', { class: 'vacio', text: 'Todavía no hay publicaciones anotadas.' }));
      }
      c.appendChild(h('div', { class: 'dos-columnas' }, izq, der));
    });
  };


  /* ---------- Listas con «Ver más» ---------- */
  /* o.columnas + o.clase: la lista va como tabla; o.tocable: cada fila es un botón (lleva flecha);
     o.orden: una clave de orden por columna (o null); se puede ordenar cuando ya está cargado todo.
     o.pie(desde, total): texto del pie; o.vacioGrande(): vacío claro. */
  function comparar(a, b) {
    if (a === null || a === undefined || a === '') { return (b === null || b === undefined || b === '') ? 0 : 1; }
    if (b === null || b === undefined || b === '') { return -1; }
    if (typeof a === 'number' && typeof b === 'number') { return a - b; }
    return String(a).localeCompare(String(b), 'es');
  }
  function listaPaginada(destino, o) {
    vaciar(destino);
    var lista = h('div', { class: 'lista' });
    var pie = h('div', { class: 'pie-lista' });
    var cab = o.columnas ? tablaCab(o.columnas, o.tocable) : null;
    var caja = o.columnas ? h('div', { class: 'tabla ' + (o.clase || '') + (o.tocable ? ' tabla-tocable' : '') }, cab, lista) : lista;
    destino.appendChild(caja); destino.appendChild(pie);
    var desde = 0, total = 0, cargando = false, todas = [], ordenada = null;
    function habilitarOrden() {
      if (!o.orden || !cab || cab.getAttribute('data-orden')) { return; }
      cab.setAttribute('data-orden', '1'); cab.removeAttribute('aria-hidden');
      o.orden.forEach(function (clave, i) {
        if (!clave) { return; }
        var th = cab.children[i], texto = o.columnas[i];
        vaciar(th).appendChild(h('button', { type: 'button', class: 'cab-orden', 'aria-label': 'Ordenar por ' + texto.toLowerCase(), text: texto, on: { click: function () {
          var asc = !(ordenada && ordenada.i === i && ordenada.asc);
          ordenada = { i: i, asc: asc };
          todas.sort(function (x, y) {
            /* «grupo» (la moneda) va siempre en el mismo orden: no se invierte con la columna */
            var g = clave.grupo ? clave.grupo(x) - clave.grupo(y) : 0;
            if (g) { return g; }
            var r = comparar(clave(x), clave(y)); return asc ? r : -r;
          });
          vaciar(lista); todas.forEach(function (f) { lista.appendChild(o.fila(f)); });
          Array.prototype.forEach.call(cab.children, function (s, j) { if (j === i) { s.setAttribute('aria-sort', asc ? 'ascending' : 'descending'); } else { s.removeAttribute('aria-sort'); } });
        } } }));
      });
    }
    function cargar() {
      if (cargando) { return Promise.resolve(); }
      cargando = true;
      return o.pedir(desde).then(function (d) {
        total = d.total || 0;
        var primera = !desde;
        (d.filas || []).forEach(function (f) { todas.push(f); lista.appendChild(o.fila(f)); });
        desde += (d.consumidas || (d.filas || []).length);
        vaciar(pie);
        if (!desde && o.vacioGrande) { vaciar(destino).appendChild(o.vacioGrande()); }
        else if (!desde) { pie.appendChild(h('span', { class: 'vacio', text: o.vacio })); }
        else {
          pie.appendChild(h('span', { class: 'tabular', text: o.pie ? o.pie(desde, total) : 'Mostrando ' + num(desde) + ' de ' + num(total) }));
          if (desde < total) { pie.appendChild(h('button', { type: 'button', class: 'btn btn-secundario btn-chico', text: 'Ver más', on: { click: function () { cargar(); } } })); }
          else if (o.orden && ordenada === null && total > 1) { habilitarOrden(); }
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
  var estPers = { tab: 'personas', busq: { personas: '', sanes: '' }, estadoSan: '' };
  RENDER.personas = function (c, vivo, cab, sub) {
    if (sub && sub.t === 'persona') { fichaPersona(c, sub.id, vivo); return; }
    if (sub && sub.t === 'san') { fichaSan(c, sub.id, vivo); return; }
    var estadosConocidos = [];
    var puedeResumen = nivelDe('resumen') >= 1;
    var pre = puedeResumen ? rpc('admin_resumen').then(function (d) { estadosConocidos = Object.keys((d && d.sanes) || {}); }, function () {}) : Promise.resolve();
    function pintar() {
      if (!vivo()) { return; }
      var tab = estPers.tab;
      $('panel').classList.remove('con-ficha');
      vaciar(c);
      c.appendChild(pestanas([['personas', 'Personas'], ['sanes', 'Sanes']], tab, function (t) { estPers.tab = t; pintar(); }));
      var inp = h('input', { type: 'search', 'aria-label': tab === 'personas' ? 'Buscar persona' : 'Buscar san',
        placeholder: tab === 'personas' ? 'Nombre, correo completo o teléfono' : 'Nombre del san', value: estPers.busq[tab], autocomplete: 'off' });
      var sel = null;
      if (tab === 'sanes' && estadosConocidos.length) {
        sel = h('select', { 'aria-label': 'Estado del san' }, h('option', { value: '', text: 'Todos los estados' }),
          estadosConocidos.map(function (e) { return h('option', { value: e, text: nombreEstadoSan(e, true) }); }));
        sel.value = estPers.estadoSan;
      }
      var zona = h('div');
      var tBusca = null;
      function buscar() { clearTimeout(tBusca); estPers.busq[tab] = inp.value.trim(); if (sel) { estPers.estadoSan = sel.value; } lista(); }
      inp.addEventListener('input', function () { clearTimeout(tBusca); tBusca = setTimeout(buscar, 300); });
      if (sel) { sel.addEventListener('change', buscar); }
      var form = h('form', { class: 'buscar', role: 'search', on: { submit: function (ev) { ev.preventDefault(); buscar(); } } },
        h('span', { class: 'buscar-campo' }, icono('buscar', 18), inp), sel, h('button', { class: 'btn btn-secundario', type: 'submit', text: 'Buscar' }));
      c.appendChild(form); c.appendChild(zona);
      function lista() {
        if (tab === 'personas') {
          return listaPaginada(zona, {
            columnas: ['Persona', 'Sanes', 'Organiza', 'Desde'], clase: 't-personas', tocable: true,
            orden: [function (f) { return (f.nombre || '').toLowerCase(); }, function (f) { return +f.sanes || 0; }, function (f) { return +f.organiza || 0; }, function (f) { return f.desde; }],
            vacio: 'No encontramos personas con esa búsqueda.',
            pedir: function (d) { return rpc('admin_personas', { p_buscar: estPers.busq.personas, p_limite: 30, p_desde: d }); },
            fila: function (f) {
              return h('button', { type: 'button', class: 'fila', on: { click: function () { irRuta('personas', { t: 'persona', id: f.id }, { volver: 'Volver a la lista' }); } } },
                h('span', { class: 'celda-principal' }, h('span', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), f.de_prueba ? etiqueta('Prueba', 'neutro') : null),
                  h('span', { class: 'fila-meta', text: f.correo || '—' })),
                celda(num(f.sanes), 'Sanes', 'celda-num'), celda(num(f.organiza), 'Organiza', 'celda-num'), celda(fecha(f.desde), 'Desde'), chevron());
            }
          });
        }
        var porCuota = function (f) { return +f.cuota || 0; };
        porCuota.grupo = function (f) { return f.moneda === 'USD' ? 1 : 0; }; /* no se mezclan monedas: pesos antes */
        return listaPaginada(zona, {
          columnas: ['San', 'Estado', 'Miembros', 'Cuota', 'Próxima fecha'], clase: 't-sanes', tocable: true,
          orden: [function (f) { return (f.nombre || '').toLowerCase(); }, function (f) { return nombreEstadoSan(f.estado); }, function (f) { return +f.miembros || 0; },
            porCuota, function (f) { return f.proxima_fecha; }],
          vacio: 'No encontramos sanes con esa búsqueda.',
          pedir: function (d) { var a = { p_buscar: estPers.busq.sanes, p_limite: 30, p_desde: d }; if (estPers.estadoSan) { a.p_estado = estPers.estadoSan; } return rpc('admin_sanes', a); },
          fila: function (f) {
            return h('button', { type: 'button', class: 'fila', on: { click: function () { irRuta('personas', { t: 'san', id: f.id }, { volver: 'Volver a la lista' }); } } },
              h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), h('span', { class: 'fila-meta', text: 'Organiza ' + (f.organiza || '—') })),
              celda(nombreEstadoSan(f.estado) + (f.plus ? ' · Plus' : ''), 'Estado'),
              celda(num(f.miembros), 'Miembros', 'celda-num'), celda(dinero(f.cuota, f.moneda), 'Cuota', 'celda-num'),
              celda(f.proxima_fecha ? fechaDia(f.proxima_fecha) : 'Sin fecha', 'Próxima'), chevron());
          }
        });
      }
      lista();
    }
    return pre.then(pintar);
  };
  function plural(n, uno, varios) { return num(n) + ' ' + (n === 1 ? uno : varios); }

  function fichaBase(c, sec) {
    vaciar(c);
    $('panel').classList.add('con-ficha');
    c.appendChild(h('button', { type: 'button', class: 'btn btn-texto volver', on: { click: function () { atras(sec); } } }, icono('atras', 18), textoVolver()));
    var cuerpo = h('div', { class: 'cuerpo' }, esqueleto());
    c.appendChild(cuerpo);
    return cuerpo;
  }
  /* Al abrir una ficha: arriba de todo y con el foco en su título */
  function focoFicha(cuerpo) {
    window.scrollTo(0, 0);
    var t = cuerpo.querySelector('h1');
    if (t) { t.setAttribute('tabindex', '-1'); t.focus({ preventScroll: true }); }
  }
  function datos(pares) {
    var dl = h('dl', { class: 'datos' });
    pares.forEach(function (p) { dl.appendChild(h('div', null, h('dt', { text: p[0] }), h('dd', null, p[1]))); });
    return dl;
  }
  /* Una frase por tipo de error de un aviso que falló */
  function fraseDeError(e) {
    var t = String(e || '');
    if (/no registrado|not ?registered|unregistered/i.test(t)) { return 'El celular ya no está registrado para recibir notificaciones; se arregla cuando abra la app.'; }
    if (/131026|undeliverable|no tiene whatsapp|not a whatsapp/i.test(t)) { return 'Ese número no tiene WhatsApp o no pudo recibir el aviso.'; }
    if (/131047|ventana|re-?engagement|24 ?h/i.test(t)) { return 'Pasó la ventana de 24 horas de Meta y esa plantilla no estaba disponible.'; }
    if (/rechaz|rejected|paused|disabled|plantilla/i.test(t)) { return 'La plantilla de Meta no está aprobada: Meta no deja salir este aviso.'; }
    if (/timeout|respond|conexi|network|503|502/i.test(t)) { return 'El proveedor no respondió. Se puede volver a intentar.'; }
    return '';
  }
  function filaAvisoFallido(f, enlazar, volver) {
    var k = canal(f.canal);
    var frase = fraseDeError(f.error);
    var puedeFicha = enlazar && f.persona_id && nivelDe('personas') >= 1;
    var texto = h('span', { class: 'falla-texto' },
      h('span', { class: 'falla-titulo', text: k[1] + ' · ' + (f.plantilla ? (PLANTILLAS[f.plantilla] || bonito(f.plantilla)) : 'sin plantilla') }),
      h('span', { class: 'falla-meta', text: (f.error || 'sin detalle') + ' · ' + cuando(f.creado) }),
      frase ? h('span', { class: 'falla-frase', text: frase }) : null,
      f.persona_nombre ? (puedeFicha
        ? h('button', { type: 'button', class: 'enlace falla-persona', text: f.persona_nombre, on: { click: function () { irRuta('personas', { t: 'persona', id: f.persona_id }, { volver: volver }); } } })
        : h('span', { class: 'falla-meta', text: f.persona_nombre })) : null);
    return h('li', null, h('span', { class: 'tesela tesela-chica', 'aria-hidden': 'true' }, icono(k[2], 20)), texto);
  }

  function fichaPersona(c, id, vivo) {
    var cuerpo = fichaBase(c, 'personas');
    rpc('admin_persona', { p_id: id }).then(function (p) {
      if (!vivo()) { return; }
      vaciar(cuerpo);
      var nombre = p.nombre || 'Sin nombre';
      cuerpo.appendChild(h('div', { class: 'ficha-cab' }, h('span', { class: 'avatar', 'aria-hidden': 'true', text: iniciales(p.nombre) }),
        h('div', { class: 'ficha-cab-texto' }, h('h1', { text: nombre }))));
      var pares = [['Correo', p.correo || '—'], ['Teléfono', p.telefono || '—']];
      if (p.whatsapp !== undefined) { pares.push(['WhatsApp vinculado', p.whatsapp ? 'Sí' : 'No']); }
      pares.push(['En MiSan desde', fecha(p.desde)], ['Acceso al back office', p.acceso ? nombreRol(p.acceso.rol) : 'Ninguno']);
      cuerpo.appendChild(datos(pares));
      cuerpo.appendChild(h('p', { class: 'sub', text: 'Ver esta ficha queda anotado en la bitácora.' }));
      var filas = (p.sanes || []).map(function (s) {
        return h('button', { type: 'button', class: 'fila', on: { click: function () { irRuta('personas', { t: 'san', id: s.id }, { volver: 'Volver a ' + nombre }); } } },
          h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: s.nombre })),
          celda(nombreEstadoSan(s.estado), 'Estado'),
          celda(s.papel === 'organiza' ? 'Lo organiza' : 'Participa', 'Papel', 'fila-meta'), chevron());
      });
      cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Sanes'),
        filas.length ? tabla('t-sanes-persona', ['San', 'Estado', 'Papel'], filas, true) : h('p', { class: 'vacio', text: 'No está en ningún san.' })));
      if (Array.isArray(p.reportes)) {
        var lr = p.reportes.map(function (r) {
          var puede = nivelDe('reportes') >= 1;
          return h(puede ? 'button' : 'div', { type: puede ? 'button' : null, class: 'fila fila-simple', on: puede ? { click: function () { irRuta('reportes', { t: 'reporte', id: r.id }, { volver: 'Volver a ' + nombre }); } } : null },
            diaYHora(r.creado), h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: r.texto }),
              h('span', { class: 'fila-meta', text: (r.origen === 'error' ? 'Error de la app · ' : '') + nombreEstadoReporte(r.estado) })), puede ? chevron() : null);
        });
        cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Reportes de esta persona'),
          lr.length ? h('div', { class: 'lista lista-corta' }, lr) : h('p', { class: 'vacio', text: 'No ha escrito ningún reporte.' })));
      }
      if (Array.isArray(p.fallos)) {
        cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Avisos que le fallaron'),
          p.fallos.length ? h('ul', { class: 'fallos' }, p.fallos.map(function (f) { return filaAvisoFallido(f, false); })) : h('p', { class: 'vacio', text: 'No tiene avisos fallidos.' })));
      }
      focoFicha(cuerpo);
    }).catch(function (e) { vaciar(cuerpo); errorEn(cuerpo, e); });
  }

  function isoLocal(d) {
    function dos(n) { return (n < 10 ? '0' : '') + n; }
    return d.getFullYear() + '-' + dos(d.getMonth() + 1) + '-' + dos(d.getDate());
  }
  function masMeses(n) { var d = new Date(); d.setMonth(d.getMonth() + n); return isoLocal(d); }
  function diaDeFecha(s) {
    var p = String(s || '').slice(0, 10).split('-');
    return p.length === 3 ? diaCorto(new Date(+p[0], +p[1] - 1, +p[2]).toISOString()) : '—';
  }
  /* La ronda: los puestos del san en fila. Cuadro lleno = ya se entregó; coral = la próxima; vacío = lo que falta. */
  function ronda(fechas) {
    var prox = -1;
    fechas.forEach(function (f, i) { if (prox < 0 && !f.entregada) { prox = i; } });
    var ol = h('ol', { class: 'ronda' });
    fechas.forEach(function (f, i) {
      var est = f.entregada ? 'entregada' : (i === prox ? 'proxima' : 'pendiente');
      ol.appendChild(h('li', { class: 'puesto puesto-' + est },
        h('span', { class: 'oculto-visual', text: 'Fecha ' + f.n + ', ' + (f.entregada ? 'entregada' : (i === prox ? 'la próxima' : 'pendiente')) + ', ' + fechaDia(f.fecha) + '. ' }),
        h('span', { class: 'puesto-cuadro', 'aria-hidden': 'true', text: String(f.n) }),
        h('span', { class: 'puesto-fecha', 'aria-hidden': 'true', text: diaDeFecha(f.fecha) })));
    });
    return ol;
  }

  function fichaSan(c, id, vivo) {
    var cuerpo = fichaBase(c, 'personas');
    function cargar() {
      return rpc('admin_san', { p_id: id }).then(function (s) {
        if (!vivo()) { return; }
        vaciar(cuerpo);
        var plus = s.plus || {};
        var nombreSan = s.nombre || 'Sin nombre';
        cuerpo.appendChild(h('div', { class: 'ficha-cab' }, h('div', { class: 'ficha-cab-texto' }, h('h1', { text: nombreSan }))));
        var org = s.organiza || {};
        var puedePersonas = nivelDe('personas') >= 1;
        cuerpo.appendChild(datos([
          ['Estado', nombreEstadoSan(s.estado)],
          ['Lo organiza', org.id && puedePersonas ? h('button', { type: 'button', class: 'enlace', text: org.nombre || 'Ver persona', on: { click: function () { irRuta('personas', { t: 'persona', id: org.id }, { volver: 'Volver a ' + nombreSan }); } } }) : (org.nombre || '—')],
          ['Cuota', dinero(s.cuota, s.moneda)],
          ['Plus', plus.activo ? 'Activo' + (plus.hasta ? ' hasta ' + fechaDia(plus.hasta) : ' sin fecha de fin') : 'No tiene']
        ]));
        var lm = (s.miembros || []).map(function (m) {
          var abre = m.persona_id && puedePersonas;
          return h(abre ? 'button' : 'div', { type: abre ? 'button' : null, class: 'fila', on: abre ? { click: function () { irRuta('personas', { t: 'persona', id: m.persona_id }, { volver: 'Volver a ' + nombreSan }); } } : null },
            h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: m.nombre || 'Sin nombre' })),
            celda(plural(m.numeros, 'número', 'números'), 'Números', 'fila-meta celda-num'), abre ? chevron() : h('span'));
        });
        cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Miembros'), lm.length ? tabla('t-miembros', ['Persona', 'Números'], lm, true) : h('p', { class: 'vacio', text: 'Todavía no tiene miembros.' })));
        var fechas = s.fechas || [];
        var lf = fechas.map(function (f) {
          var pg = f.pagos || {};
          return h('div', { class: 'fila' },
            h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: 'Fecha ' + f.n + ' · ' + fechaDia(f.fecha) })),
            celda(f.entregada ? 'Entregada' : 'Pendiente', 'Entrega'),
            h('span', { class: 'celda fila-meta celda-ancha' }, h('span', { class: 'rot', text: 'Pagos: ' }), num(pg.confirmados) + ' confirmados · ' + num(pg.esperando) + ' por revisar · ',
              (pg.pendientes > 0 ? h('strong', { class: 'sin-pagar' }, icono('alerta', 14), num(pg.pendientes) + ' sin pagar') : num(pg.pendientes) + ' sin pagar')));
        });
        cuerpo.appendChild(h('div', { class: 'bloque' }, titulo('Fechas de entrega'),
          fechas.length ? h('div', null, ronda(fechas), tabla('t-fechas', ['Fecha', 'Entrega', 'Pagos'], lf)) : h('p', { class: 'vacio', text: 'Todavía no tiene fechas.' })));

        /* Lo último: cambiar el Plus. Último recurso, cerrado, sin botón rojo lleno. */
        if (nivelDe('personas') >= 2) { cuerpo.appendChild(bloquePlus(s, plus, nombreSan, cargar)); }
        focoFicha(cuerpo);
      }).catch(function (e) { vaciar(cuerpo); errorEn(cuerpo, e); });
    }
    function cambiarPlus(args, ok) {
      return rpc('admin_san_plus', args).then(function () { aviso(ok); return cargar(); }).catch(function (e) { errorEn(null, e); });
    }
    function bloquePlus(s, plus, nombreSan) {
      var modo = (plus.activo && !plus.hasta) ? 'fin' : 'fecha';
      var hasta = h('input', { type: 'date', id: 'plus-hasta', 'aria-describedby': 'plus-hasta-letras' });
      hasta.value = plus.hasta ? String(plus.hasta).slice(0, 10) : '';
      var letras = h('p', { class: 'ayuda', id: 'plus-hasta-letras' });
      var err = h('p', { class: 'error', role: 'alert', hidden: true });
      var segmento = h('div', { class: 'segmento segmento-chico', role: 'group', 'aria-label': '¿Hasta cuándo?' });
      var campoFecha = h('label', { class: 'campo' }, h('span', { text: 'Fecha' }), hasta);
      function pintarModo() {
        Array.prototype.forEach.call(segmento.children, function (b) { b.setAttribute('aria-pressed', b.getAttribute('data-modo') === modo ? 'true' : 'false'); });
        campoFecha.hidden = modo === 'fin'; atajos.hidden = modo === 'fin';
        letras.textContent = modo === 'fin' ? 'Sin fecha de fin: queda activo hasta que alguien lo quite.' : (hasta.value ? 'Hasta el ' + fechaDia(hasta.value) + '.' : 'Elige una fecha.');
        err.hidden = true;
      }
      [['fecha', 'Hasta una fecha'], ['fin', 'Sin fecha de fin']].forEach(function (m) {
        segmento.appendChild(h('button', { type: 'button', 'data-modo': m[0], text: m[1], on: { click: function () { modo = m[0]; pintarModo(); } } }));
      });
      var atajos = h('div', { class: 'atajos' }, [1, 3].map(function (n) {
        return h('button', { type: 'button', class: 'btn btn-secundario btn-chico', text: '+' + n + (n === 1 ? ' mes' : ' meses'), on: { click: function () { hasta.value = masMeses(n); modo = 'fecha'; pintarModo(); } } });
      }));
      hasta.addEventListener('input', pintarModo); hasta.addEventListener('change', pintarModo);
      var acciones = h('div', { class: 'acciones' });
      var cambiar = h('button', { type: 'button', class: 'btn btn-secundario', text: plus.activo ? 'Cambiar fecha de Plus' : 'Activar Plus', on: { click: function () {
        var h2 = modo === 'fin' ? null : (hasta.value || null);
        if (modo === 'fecha' && !h2) { err.textContent = 'Elige una fecha o «Sin fecha de fin».'; err.hidden = false; hasta.focus(); return; }
        confirmar(plus.activo ? 'Cambiar el Plus' : 'Activar Plus',
          (plus.activo ? 'Se cambiará el Plus de «' : 'Se activará Plus para «') + nombreSan + '»' + (h2 ? ' hasta el ' + fechaDia(h2) + '.' : ' sin fecha de fin.') + ' Queda anotado en la bitácora.',
          plus.activo ? 'Cambiar' : 'Activar Plus', false, acciones).then(function (si) {
          if (si) { cambiarPlus({ p_id: id, p_activo: true, p_hasta: h2 }, 'Listo. Plus activo.'); }
        });
      } } });
      acciones.appendChild(cambiar);
      if (plus.activo) {
        var quitar = h('button', { type: 'button', class: 'btn btn-peligro', on: { click: function () {
          confirmar('Quitar Plus', 'Se quitará Plus a «' + nombreSan + '». Queda anotado en la bitácora.', 'Quitar Plus', true, acciones).then(function (si) {
            if (si) { cambiarPlus({ p_id: id, p_activo: false }, 'Listo. Plus quitado.'); }
          });
        } } }, icono('quitar', 18), 'Quitar Plus');
        acciones.appendChild(quitar);
      }
      pintarModo();
      return h('details', { class: 'intervencion' }, h('summary', { text: 'Cambiar el Plus de este san (último recurso)' }),
        h('p', { class: 'ayuda', text: 'Desde el panel nunca se toca dinero. Cambia el Plus solo si no queda otra salida; cada cambio queda anotado en la bitácora.' }),
        segmento, h('div', { class: 'plus-fecha' }, campoFecha, atajos), letras, err, acciones);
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
  /* [texto, tono]: solo lo que pide hacer algo lleva etiqueta de color */
  var ESTADO_PLANTILLA = { approved: ['Aprobada', null], pending: ['En revisión', null], rejected: ['Rechazada', 'falla'], paused: ['Pausada por Meta', 'falla'], disabled: ['Desactivada', 'falla'] };
  var QUE_HACER = {
    rejected: 'Meta la rechazó, así que este aviso no sale por WhatsApp. El motivo lo da Meta en su administrador: corrígela allí y vuelve a enviarla.',
    paused: 'Meta la pausó por baja calidad y no sale hasta que la reactive. Revisa el motivo en su administrador.',
    disabled: 'Meta la desactivó. Hay que crear una plantilla nueva.',
    sin_registrar: 'Todavía no está registrada en Meta, así que este aviso no sale por WhatsApp.'
  };
  var MOTIVOS_OMITIDO = {
    vencido: 'esperó más de 18 horas en cola', sin_permiso: 'la persona ya no tiene permiso (se dio de baja o cambió de celular)',
    tope_destino: 'pasó del tope por persona', tope_diario: 'pasó del tope de mensajes al día', otro: 'otro motivo'
  };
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
  function fichaCanal(clave, sub, estadoEl, metricas, nota) {
    var c = canal(clave);
    return h('div', { class: 'ficha canal canal-' + clave },
      h('div', { class: 'canal-cab' }, h('span', { class: 'tesela', 'aria-hidden': 'true' }, icono(c[2], 20)),
        h('div', { class: 'canal-nombre' }, h('h3', { text: c[0] }), h('p', { text: sub })), estadoEl),
      h('div', { class: 'metricas' }, metricas), nota || null);
  }
  function resumenOmitidos(m) {
    var ks = Object.keys(m || {}).filter(function (k) { return +m[k] > 0; });
    if (!ks.length) { return null; }
    return h('p', { class: 'canal-nota' }, 'Omitidos: ' + ks.map(function (k) { return num(m[k]) + ' ' + (MOTIVOS_OMITIDO[k] || k); }).join(' · ') + '.');
  }
  /* Días que faltan para una fecha AAAA-MM-DD (hoy cuenta 0) */
  function diasPara(s) {
    var p = String(s || '').slice(0, 10).split('-');
    if (p.length !== 3) { return null; }
    var hoy = new Date(); hoy.setHours(0, 0, 0, 0);
    return Math.round((new Date(+p[0], +p[1] - 1, +p[2]) - hoy) / 86400000);
  }
  function enPalabras(s) {
    var d = diasPara(s);
    if (d === null) { return ''; }
    return fechaDia(s) + ' · ' + (d < 0 ? 'ya pasó' : (d === 0 ? 'es hoy' : (d === 1 ? 'falta 1 día' : 'faltan ' + d + ' días')));
  }

  function bloqueWhatsapp(wa, editar, recargar, cab, mensaje, lugar) {
    var estado = wa.numero_publico === null || wa.numero_publico === undefined ? ['Falta el número de MiSan', 'oro'] : (wa.pausado ? ['En pausa', 'oro'] : ['Encendido', null]);
    var u = wa.ultimas_24h || wa.hoy || {};
    var caja = h('div', { class: 'wa' });
    if (mensaje && lugar === 'arriba') { caja.appendChild(h('p', { class: 'nota', role: 'status', text: mensaje })); }
    var tarjeta = fichaCanal('whatsapp', 'Últimas 24 horas · ' + (wa.vinculados === 1 ? '1 persona conectada' : num(wa.vinculados) + ' personas conectadas'),
      h('span', { class: 'canal-estado' }, estado[1] ? etiqueta(estado[0], estado[1]) : h('span', { class: 'estado-simple', text: estado[0] })),
      [metrica(u.enviados, 'enviado', 'enviados'), metrica(u.pendientes, 'en cola', 'en cola'), metrica(u.omitidos, 'omitido', 'omitidos'), metrica(u.fallidos, 'fallido', 'fallidos', true)],
      resumenOmitidos(wa.omitidos_motivos));
    var lp = h('div', { class: 'lista plantillas' });
    (wa.plantillas || []).forEach(function (p) {
      var sinReg = p.estado === null || p.estado === undefined;
      var e = sinReg ? ['Sin registrar en Meta', 'oro'] : (ESTADO_PLANTILLA[p.estado] || [String(p.estado), null]);
      var que = sinReg ? QUE_HACER.sin_registrar : (e[1] === 'falla' ? QUE_HACER[p.estado] : null);
      lp.appendChild(h('div', { class: 'fila' }, h('span', { class: 'plantilla-texto' }, h('span', { class: 'fila-titulo', text: PLANTILLAS[p.nombre] || bonito(p.nombre) }),
        PLANTILLA_PARA[p.nombre] ? h('span', { class: 'plantilla-para', text: PLANTILLA_PARA[p.nombre] }) : null,
        que ? h('span', { class: 'plantilla-que', text: que }) : null),
        e[1] ? etiqueta(e[0], e[1]) : h('span', { class: 'estado-simple', text: e[0] })));
    });
    var plantillas = h('div', { class: 'bloque' }, titulo('Plantillas en Meta', 'Meta las revisa antes de dejarlas salir.'),
      (wa.plantillas || []).length ? lp : h('p', { class: 'vacio', text: 'Todavía no hay plantillas registradas.' }));

    var ajustes = h('details', { class: 'ajustes', open: editar ? (lugar === 'limites' || lugar === 'gratis') : true },
      h('summary', { text: 'Ajustes de WhatsApp' }));
    var partes = { tarjeta: tarjeta, plantillas: plantillas, ajustes: ajustes, caja: caja };
    if (!editar) {
      ajustes.appendChild(h('dl', { class: 'limites-datos' },
        [['Tope de mensajes al día', num(wa.tope_diario)], ['Tope por persona al día', num(wa.tope_destino)],
          ['Número de WhatsApp de MiSan', wa.numero_publico || 'Sin número'], ['Gratis para todos hasta', wa.gratis_hasta ? enPalabras(wa.gratis_hasta) : 'Sin fecha']].map(function (p) {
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
        zonaPausa.appendChild(h('button', { type: 'button', class: 'btn btn-principal', on: { click: function () { guardar('wa_pausado', 'no', null, 'Listo. Los envíos de WhatsApp siguen.', 'arriba'); } } }, icono('seguir', 18), 'Reanudar los envíos de WhatsApp'));
      } else {
        var bp = h('button', { type: 'button', class: 'btn btn-secundario', on: { click: function () { pedirConfirmacion(bp); } } }, icono('pausa', 18), 'Pausar los envíos de WhatsApp');
        zonaPausa.appendChild(bp);
      }
    }
    function pedirConfirmacion(bp) {
      zonaPausa.classList.add('con-confirma');
      confirmar('Pausar WhatsApp', 'Mientras esté en pausa no sale ningún WhatsApp. Lo que lleve más de 18 horas en cola ya no se envía.', 'Sí, pausar WhatsApp', false, bp,
        { no: 'Seguir enviando', reemplaza: true }).then(function (si) {
        zonaPausa.classList.remove('con-confirma');
        if (si) { guardar('wa_pausado', 'si', null, 'WhatsApp en pausa: no sale nada hasta que lo reanudes.', 'arriba'); }
      });
    }
    function guardar(clave, valor, errorEl, mensajeOk, donde) {
      if (errorEl) { errorEl.hidden = true; }
      return rpc('admin_avisos_guardar', { p_clave: clave, p_valor: valor }).then(function () { recargar(mensajeOk || 'Guardado.', donde || 'arriba'); })
        .catch(function (e) {
          if (e.codigo === 'dato_invalido' && errorEl) { errorEl.textContent = MENSAJES.dato_invalido; errorEl.hidden = false; }
          else { errorEn(errorEl ? null : caja, e); }
        });
    }
    botonPausa();

    /* ---- Límites: tres campos y un solo botón ---- */
    var mayor = wa.san_mayor && wa.san_mayor.miembros > 1 ? wa.san_mayor : null;
    var necesita = mayor ? mayor.miembros - 1 : 0;
    var CAMPOS = [
      { clave: 'wa_tope_diario', rotulo: 'Tope de mensajes al día', atr: { type: 'number', inputmode: 'numeric', min: 1, max: 2000 }, valor: wa.tope_diario,
        ayuda: 'Entre 1 y 2000. Es el tope de MiSan; Meta tiene el suyo (en «Consumo»).', msg: 'Escribe un número entre 1 y 2000.', ok: function (v) { return /^\d+$/.test(v) && +v >= 1 && +v <= 2000; } },
      { clave: 'wa_tope_destino', rotulo: 'Tope por persona al día', atr: { type: 'number', inputmode: 'numeric', min: 1, max: 100 }, valor: wa.tope_destino,
        ayuda: 'Entre 1 y 100.', msg: 'Escribe un número entre 1 y 100.', ok: function (v) { return /^\d+$/.test(v) && +v >= 1 && +v <= 100; } },
      { clave: 'wa_numero_publico', rotulo: 'Número de WhatsApp de MiSan', atr: { type: 'text', inputmode: 'numeric', autocomplete: 'off' }, valor: wa.numero_publico,
        ayuda: 'Solo números, con el código del país.', msg: 'Solo números, con el código del país. Ejemplo: 18095550100.', ok: function (v) { return v === '' || /^[1-9]\d{7,14}$/.test(v); } }
    ];
    var guardando = false, errorGeneral = null;
    var enviar = h('button', { type: 'submit', class: 'btn btn-principal', text: 'Guardar cambios', disabled: true });
    var form = h('form', { class: 'wa-limites', novalidate: true });
    var topeCampo = null;
    CAMPOS.forEach(function (c, i) {
      var id = 'lim-' + i;
      c.original = c.valor === null || c.valor === undefined ? '' : String(c.valor);
      c.inp = h('input', Object.assign({ id: id }, c.atr)); c.inp.value = c.original;
      c.err = h('p', { class: 'error', id: id + '-error', hidden: true });
      var desc = [id + '-ayuda'];
      var extra = null;
      if (c.clave === 'wa_tope_destino') {
        topeCampo = c;
        c.alerta = h('p', { class: 'alerta-campo', id: id + '-alerta', hidden: true });
        extra = [h('p', { class: 'ayuda', id: id + '-san', text: mayor
          ? '«' + mayor.nombre + '» tiene ' + num(mayor.miembros) + ' personas: quien cobra recibe hasta ' + num(necesita) + ' avisos en un día, así que el tope debe ser ' + num(necesita) + ' o más.'
          : 'En un san de 27 personas, quien cobra recibe hasta 26 avisos en un día: el tope por persona tiene que cubrirlo.' }), c.alerta];
        desc.push(id + '-san', id + '-alerta');
      }
      desc.push(id + '-error');
      c.inp.setAttribute('aria-describedby', desc.join(' '));
      c.inp.addEventListener('input', revisar); c.inp.addEventListener('change', revisar);
      form.appendChild(h('div', { class: 'wa-campo' },
        h('label', { for: id, text: c.rotulo }), c.inp,
        h('div', { class: 'wa-notas' }, h('p', { class: 'ayuda', id: id + '-ayuda', text: c.ayuda }), extra, c.err)));
    });
    form.appendChild(enviar);
    function avisoTope() {
      if (!topeCampo || !mayor) { return; }
      var v = +topeCampo.inp.value.trim();
      var corto = topeCampo.inp.value.trim() !== '' && /^\d+$/.test(topeCampo.inp.value.trim()) && v < necesita;
      vaciar(topeCampo.alerta);
      if (corto) { topeCampo.alerta.appendChild(icono('alerta', 14)); topeCampo.alerta.appendChild(document.createTextNode('El tope (' + v + ') no alcanza para «' + mayor.nombre + '».')); }
      topeCampo.alerta.hidden = !corto;
    }
    function revisar() {
      enviar.disabled = guardando || !CAMPOS.some(function (c) { return c.inp.value.trim() !== c.original; });
      avisoTope();
    }
    avisoTope();
    if (mayor && wa.tope_destino !== null && wa.tope_destino !== undefined && +wa.tope_destino < necesita) { ajustes.open = true; }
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
      function mandar() {
        if (errorGeneral && errorGeneral.parentNode) { errorGeneral.parentNode.removeChild(errorGeneral); }
        errorGeneral = null;
        guardando = true; enviar.disabled = true; enviar.textContent = 'Guardando…';
        rpc('admin_avisos_guardar_varios', { p_cambios: cambios }).then(function () { recargar('Límites guardados.', 'limites'); })
          .catch(function (e) {
            guardando = false; enviar.textContent = 'Guardar cambios'; revisar();
            errorEn(form, e);
            errorGeneral = form.firstChild && form.firstChild.classList && form.firstChild.classList.contains('error') ? form.firstChild : null;
          });
      }
      /* Un tope por persona que no alcanza deja a quien cobra sin avisos: se pregunta antes de guardarlo */
      if (mayor && cambios.wa_tope_destino !== undefined && +cambios.wa_tope_destino < necesita) {
        confirmar('Tope por persona muy bajo', 'Con tope ' + cambios.wa_tope_destino + ', en «' + mayor.nombre + '» quien cobra recibe como máximo ' + cambios.wa_tope_destino + ' de ' + necesita +
          ' avisos al día; el resto queda omitido. Queda anotado en la bitácora.', 'Guardar así', false, enviar).then(function (si) { if (si) { mandar(); } });
        return;
      }
      mandar();
    });
    ajustes.appendChild(h('h3', { class: 'ajustes-titulo', text: 'Límites' }));
    if (mensaje && lugar === 'limites') { ajustes.appendChild(h('p', { class: 'nota', role: 'status', text: mensaje })); }
    ajustes.appendChild(form);

    /* ---- Periodo gratis: una decisión de negocio, aparte, con su confirmación ---- */
    var hoyIso = isoLocal(new Date());
    var fOrig = wa.gratis_hasta ? String(wa.gratis_hasta).slice(0, 10) : '';
    var fInp = h('input', { type: 'date', id: 'gratis-hasta', min: hoyIso, 'aria-describedby': 'gratis-letras gratis-error' });
    fInp.value = fOrig;
    var fLetras = h('p', { class: 'ayuda', id: 'gratis-letras' });
    var fErr = h('p', { class: 'error', id: 'gratis-error', hidden: true });
    var fBtn = h('button', { type: 'submit', class: 'btn btn-principal', text: 'Guardar periodo gratis', disabled: true });
    function fRevisar() {
      fBtn.disabled = fInp.value === fOrig;
      fLetras.textContent = fInp.value ? enPalabras(fInp.value) : 'Sin fecha: hoy no hay periodo gratis.';
    }
    fInp.addEventListener('input', fRevisar); fInp.addEventListener('change', fRevisar);
    fRevisar();
    var formGratis = h('form', { class: 'periodo-gratis', novalidate: true, on: { submit: function (ev) {
      ev.preventDefault();
      var v = fInp.value.trim();
      fErr.hidden = true; fInp.removeAttribute('aria-invalid');
      var mal = !/^\d{4}-\d{2}-\d{2}$/.test(v) ? 'Elige una fecha.' : (v < hoyIso ? 'Elige una fecha de hoy en adelante: una fecha pasada corta el periodo gratis al instante.' : '');
      if (mal) { fErr.textContent = mal; fErr.hidden = false; fInp.setAttribute('aria-invalid', 'true'); fInp.focus(); return; }
      if (v === fOrig) { return; }
      var n = wa.sanes_sin_plus;
      confirmar('Cambiar el periodo gratis', 'Desde el ' + fechaDia(v) + (n !== undefined && n !== null ? ', ' + plural(n, 'san sin Plus deja', 'sanes sin Plus dejan') + ' de recibir avisos por WhatsApp' : ', los sanes sin Plus dejan de recibir avisos por WhatsApp') + '. Queda anotado en la bitácora.',
        'Guardar periodo gratis', false, fBtn).then(function (si) {
        if (!si) { return; }
        fBtn.disabled = true;
        rpc('admin_avisos_guardar_varios', { p_cambios: { wa_gratis_hasta: v } }).then(function () { recargar('Periodo gratis guardado.', 'gratis'); })
          .catch(function (e) { fBtn.disabled = false; if (e.codigo === 'dato_invalido') { fErr.textContent = 'Esa fecha no sirve. Elige una de hoy en adelante.'; fErr.hidden = false; } else { errorEn(formGratis, e); } });
      });
    } } },
      h('h3', { class: 'ajustes-titulo', text: 'Periodo gratis' }),
      h('p', { class: 'ayuda', text: 'Hasta esa fecha, todos los sanes reciben avisos por WhatsApp. Después, solo los que tienen MiSan Plus.' }),
      mensaje && lugar === 'gratis' ? h('p', { class: 'nota', role: 'status', text: mensaje }) : null,
      h('div', { class: 'wa-campo' }, h('label', { for: 'gratis-hasta', text: 'Gratis para todos hasta' }), fInp, h('div', { class: 'wa-notas' }, fLetras, fErr)), fBtn);
    ajustes.appendChild(formGratis);
    return partes;
  }

  /* ---------- Consumo de WhatsApp (tarjeta de Avisos; datos que trae el servidor, nunca la llave de Meta) ---------- */
  var MESES_LARGO = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
  var MESES_CORTO = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  var LIMITES_WA = { TIER_250: '250 personas', TIER_2K: '2,000 personas', TIER_10K: '10,000 personas', TIER_100K: '100,000 personas', TIER_UNLIMITED: 'Sin límite' };
  var LIMITES_WA_N = { TIER_250: 250, TIER_2K: 2000, TIER_10K: 10000, TIER_100K: 100000 };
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
  function consumoFila(rotulo, cantidad, notaTexto, notaClase, parte, total, barraClase, ayuda) {
    var pct = total > 0 ? Math.max(0, Math.min(100, Math.round(parte / total * 100))) : 0;
    var relleno = h('span', { class: 'consumo-relleno ' + barraClase });
    relleno.style.width = pct + '%';
    return h('div', { class: 'consumo-fila' },
      h('p', { class: 'consumo-fila-rotulo' }, rotulo, ayuda ? h('span', { class: 'consumo-ayuda', text: ayuda }) : null),
      h('p', { class: 'consumo-fila-valor' }, h('strong', { text: num(cantidad) }), h('span', { class: notaClase, text: notaTexto })),
      h('span', { class: 'consumo-barra', 'aria-hidden': 'true' }, relleno));
  }
  function consumoGrafica(dias, mes, total) {
    var maximo = 0, iMax = -1;
    dias.forEach(function (x, i) { var n = +x.enviados || 0; if (n > maximo) { maximo = n; iMax = i; } });
    var barras = h('div', { class: 'consumo-barras', role: 'group' });
    var lectura = h('p', { class: 'consumo-lectura', 'aria-live': 'polite', text: maximo > 0 ? 'Más alto: ' + num(maximo) + ' el ' + diaMes(dias[iMax].dia) + '. Toca una barra para ver su día.' : 'Todavía no se ha enviado nada este mes.' });
    dias.forEach(function (x, i) {
      var n = +x.enviados || 0;
      var etq = diaMes(x.dia) + ': ' + num(n) + (n === 1 ? ' enviado' : ' enviados');
      var b = h('span', { class: 'consumo-dia' + (n > 0 ? '' : ' consumo-dia-vacio') }, i === iMax ? h('span', { class: 'consumo-valor', 'aria-hidden': 'true', text: num(n) }) : null);
      if (n > 0 && maximo > 0) { b.style.height = Math.max(3, Math.round(n / maximo * 100)) + '%'; }
      barras.appendChild(h('button', { type: 'button', class: 'consumo-col', 'aria-label': etq, on: { click: function () { lectura.textContent = etq + '.'; } } }, b));
    });
    barras.setAttribute('aria-label', 'Enviados por día' + (mes ? ' en ' + mes : '') + ': ' + num(total) + ' en total' + (maximo > 0 ? ', el día más alto ' + num(maximo) : ', ninguno todavía') + '.');
    return h('div', { class: 'consumo-grafica' }, h('h4', { class: 'consumo-subtitulo', text: 'Enviados por día' }), barras,
      dias.length ? h('div', { class: 'consumo-ejes', 'aria-hidden': 'true' },
        h('span', { text: diaMes(dias[0].dia) }), h('span', { text: dias.length > 1 ? diaMes(dias[dias.length - 1].dia) : '' })) : null, lectura);
  }
  function tarjetaConsumo(d, wa) {
    d = d || {};
    var mes = mesEnPalabras(d.mes), enviados = +d.enviados || 0, moneda = d.moneda;
    var costoTxt = moneda === 'USD' ? 'US$' + dosDecimales(d.costo) : (moneda ? dosDecimales(d.costo) + ' ' + moneda : dosDecimales(d.costo));
    var costoCifra = moneda === 'USD' ? [h('span', { class: 'consumo-moneda', text: 'US$' }), dosDecimales(d.costo)] : (moneda ? [dosDecimales(d.costo), h('span', { class: 'consumo-moneda consumo-moneda-fin', text: moneda })] : dosDecimales(d.costo));
    function cifra(valor, rotulo) { return h('div', { class: 'consumo-cifra' }, h('p', { class: 'consumo-cifra-valor' }, valor), h('p', { class: 'consumo-cifra-rotulo', text: rotulo })); }
    var calidad = CALIDAD_WA[d.calidad];
    var pie = d.actualizado ? 'Datos de Meta · actualizado ' + haceCuanto(d.actualizado) : 'Todavía no hay datos de Meta.';
    var limiteN = LIMITES_WA_N[d.limite];
    var topeMisan = wa && +wa.tope_diario;
    var pasaMeta = limiteN && topeMisan && topeMisan > limiteN;
    return h('section', { class: 'ficha consumo', 'aria-label': 'Consumo de WhatsApp' },
      h('div', { class: 'consumo-cab' }, h('h3', { text: 'Consumo de WhatsApp' }), mes ? h('p', { class: 'consumo-mes', text: mes }) : null),
      h('div', { class: 'consumo-cifras' }, cifra(num(d.recibidos || 0), 'Recibidos'), cifra(num(enviados), 'Enviados'), cifra(costoCifra, 'Costo')),
      h('div', { class: 'consumo-filas' },
        consumoFila('Dentro de la conversación', d.gratis || 0, 'gratis', 'consumo-gratis', +d.gratis || 0, enviados, 'consumo-relleno-gratis',
          'Avisos que salen dentro de las 24 horas siguientes a que la persona escribió a MiSan: Meta no los cobra.'),
        consumoFila('Avisos fuera de la conversación', d.con_costo || 0, costoTxt, 'consumo-costo', +d.con_costo || 0, enviados, 'consumo-relleno-costo',
          'Los que salen cuando la persona no ha escrito en las últimas 24 horas: los cobra Meta.')),
      consumoGrafica(Array.isArray(d.por_dia) ? d.por_dia : [], mes, enviados),
      h('dl', { class: 'consumo-estado' },
        h('div', null, h('dt', { text: 'Límite de Meta' }), h('dd', { text: LIMITES_WA[d.limite] ? (limiteN ? LIMITES_WA[d.limite] + ' distintas al día' : LIMITES_WA[d.limite]) : '—' })),
        h('div', null, h('dt', { text: 'Calidad del número' }),
          h('dd', null, h('span', { class: 'consumo-punto consumo-punto-' + (calidad ? calidad[1] : 'neutro'), 'aria-hidden': 'true' }), calidad ? calidad[0] : 'Sin datos'))),
      pasaMeta ? h('p', { class: 'alerta-campo' }, icono('alerta', 14), 'El tope de MiSan (' + num(topeMisan) + ' mensajes al día) pasa del límite de Meta (' + num(limiteN) + ' personas distintas al día).') : null,
      h('p', { class: 'consumo-pie', text: pie }));
  }
  /* Se pide aparte: si falla (o no hay permiso), solo esta tarjeta lo dice y el resto de Avisos sigue igual. */
  function cargarConsumo(lugar, vivo, wa) {
    return rpc('admin_wa_consumo').then(function (d) {
      if (!vivo() || !lugar.isConnected) { return; }
      vaciar(lugar); lugar.appendChild(tarjetaConsumo(d, wa));
    }).catch(function () {
      if (!vivo() || !lugar.isConnected) { return; }
      vaciar(lugar);
      lugar.appendChild(h('section', { class: 'ficha consumo consumo-sin' }, h('h3', { text: 'Consumo de WhatsApp' }),
        h('p', { class: 'vacio', text: 'No se pudo ver el consumo ahora. Vuelve a entrar a Avisos en un momento.' })));
    });
  }

  RENDER.avisos = function (c, vivo, cab, sub) {
    return cargarAvisos(c, vivo, cab, '', '', sub);
  };
  function cargarAvisos(c, vivo, cab, mensaje, lugar, sub) {
    return rpc('admin_avisos').then(function (d) {
      if (!vivo()) { return; }
      vaciar(c); vaciar(cab.acciones); cab.acciones.className = 'cab-acciones';
      marcarActualizado(cab);
      var wa = d.ajustes && d.ajustes.whatsapp;
      if (wa) { marcarPausa(!!wa.pausado); }
      var partes = wa ? bloqueWhatsapp(wa, nivelDe('avisos') >= 2, function (m, l) { cargarAvisos(c, vivo, cab, m, l); }, cab, mensaje, lugar) : null;
      var caja = partes ? partes.caja : h('div', { class: 'wa-sin-ajustes' });
      if (wa && wa.pausado) {
        caja.appendChild(h('p', { class: 'aviso-pausa' }, icono('pausa', 18), 'WhatsApp está en pausa' + (wa.pausado_desde ? ' desde ' + cuando(wa.pausado_desde) : '') + (wa.pausado_por ? ' · por ' + wa.pausado_por : '') + '. No sale ningún aviso.'));
      }
      var colWa = h('div', { class: 'avisos-col' });
      var colOtros = h('div', { class: 'avisos-col' });
      if (partes) { colWa.appendChild(h('div', { class: 'bloque-wa' }, titulo('WhatsApp'), partes.tarjeta)); }
      var otros = h('div', { class: 'canales' });
      (d.por_canal || []).forEach(function (k) {
        if (k.canal === 'whatsapp' && wa) { return; }
        if (k.canal === 'sms' && !k.pendientes && !k.enviados_24h && !k.fallidos_24h) { return; }
        var fem = canal(k.canal)[3];
        otros.appendChild(fichaCanal(k.canal, 'Últimas 24 horas',
          h('span', { class: 'canal-estado' }, k.fallidos_24h > 0 ? etiqueta('Con fallos', 'falla') : h('span', { class: 'estado-simple', text: 'Sin fallos' })),
          [metrica(k.enviados_24h, fem ? 'enviada' : 'enviado', fem ? 'enviadas' : 'enviados'), metrica(k.pendientes, 'en cola', 'en cola'),
            metrica(k.fallidos_24h, fem ? 'fallida' : 'fallido', fem ? 'fallidas' : 'fallidos', true)]));
      });
      if (!partes) { colWa.appendChild(h('div', { class: 'bloque-wa' }, otros.children.length ? otros : h('p', { class: 'vacio', text: 'Todavía no hay avisos.' }))); }
      else { colOtros.appendChild(h('div', { class: 'bloque' }, titulo('Otros canales'), otros.children.length ? otros : h('p', { class: 'vacio', text: 'Todavía no hay avisos.' }))); }
      var lugarConsumo = h('div', { class: 'consumo-lugar' });
      if (wa) { colWa.appendChild(lugarConsumo); colWa.appendChild(partes.plantillas); colWa.appendChild(partes.ajustes); }
      else { colWa.appendChild(h('div', { class: 'ficha limites' }, h('h3', { text: 'Ajustes' }), h('p', { class: 'vacio', text: 'Todavía no hay ajustes que cambiar aquí.' }))); }

      /* Fallos: los de las últimas 24 horas (como los contadores); los anteriores, aparte */
      var todos = d.ultimos_fallos || [];
      var corte = Date.now() - 24 * 3600 * 1000;
      var recientes = todos.filter(function (f) { return new Date(f.creado).getTime() >= corte; });
      var viejos = todos.filter(function (f) { return new Date(f.creado).getTime() < corte; });
      var volver = 'Volver a Avisos';
      var listaViejos = h('ul', { class: 'fallos', hidden: true }, viejos.map(function (f) { return filaAvisoFallido(f, true, volver); }));
      var verViejos = viejos.length ? h('button', { type: 'button', class: 'btn btn-secundario btn-chico', text: 'Ver anteriores (' + viejos.length + ')', 'aria-expanded': 'false', on: { click: function () {
        var abre = listaViejos.hidden; listaViejos.hidden = !abre;
        verViejos.setAttribute('aria-expanded', abre ? 'true' : 'false'); verViejos.textContent = abre ? 'Ocultar anteriores' : 'Ver anteriores (' + viejos.length + ')';
      } } }) : null;
      var fallos = h('div', { class: 'bloque', id: 'fallos' }, titulo('Fallos de las últimas 24 horas'),
        recientes.length ? h('ul', { class: 'fallos' }, recientes.map(function (f) { return filaAvisoFallido(f, true, volver); })) : h('p', { class: 'vacio', text: 'No hubo fallos en las últimas 24 horas.' }),
        verViejos ? h('div', { class: 'fallos-mas' }, verViejos) : null, listaViejos);
      colOtros.appendChild(fallos);
      caja.appendChild(h('div', { class: 'avisos-columnas' }, colWa, colOtros));
      c.appendChild(caja);
      if (wa) { cargarConsumo(lugarConsumo, vivo, wa); }
      if (sub && sub.t === 'fallos') { fallos.scrollIntoView(); }
    });
  }

  /* ---------- Reportes ---------- */
  var FILTROS_REPORTE = [['abierto', 'Abiertos', 'abiertos'], ['visto', 'Vistos', 'vistos'], ['resuelto', 'Resueltos', 'resueltos'], ['descartado', 'Descartados', 'descartados'], [null, 'Todos', 'reportes']];
  var ANCHO = window.matchMedia('(min-width: 1024px)');
  /* Las cuentas de prueba se ocultan o se incluyen igual en Reportes y en Opiniones: un solo interruptor, un solo valor (conPrueba). */
  function interruptorPrueba(alCambiar, texto) {
    var caja = h('input', { type: 'checkbox', id: 'incluir-prueba', role: 'switch', class: 'interruptor-caja' });
    caja.checked = conPrueba;
    caja.addEventListener('change', function () { conPrueba = caja.checked; alCambiar(); });
    return h('label', { class: 'interruptor', for: 'incluir-prueba' }, caja, h('span', { class: 'interruptor-pista', 'aria-hidden': 'true' }),
      h('span', { class: 'interruptor-texto', text: texto || 'Incluir cuentas de prueba' }));
  }
  /* Reportes lleva arriba un selector «Reportes · Opiniones». «Reportes» es la vista de siempre. */
  RENDER.reportes = function (c, vivo, cab, sub) {
    var vista = 'reportes';
    var zona = h('div', { class: 'reportes-vista' });
    var selector = h('div', { class: 'selector-reportes' });
    function pintarZona() {
      if (!vivo()) { return; }
      $('panel').classList.remove('con-ficha');
      vaciar(zona);
      var s = sub; sub = null;
      (vista === 'opiniones' ? opiniones : vista === 'encuesta' ? encuesta : reportesLista)(zona, vivo, s);
    }
    function elegirVista(v) {
      if (v === vista || !vivo()) { return; }
      vista = v;
      var t = $('panel').querySelector('.cab-sub');
      if (t) { t.textContent = v === 'opiniones' ? 'La nota y el comentario que la gente deja cuando la app le pregunta qué tal le va.' : v === 'encuesta' ? 'Lo que contestó la gente en la encuesta de misan.do/encuesta.' : SUBTITULOS.reportes; }
      pintarSelector();
      pintarZona();
    }
    function pintarSelector() {
      vaciar(selector);
      selector.appendChild(pestanas([['reportes', 'Reportes'], ['opiniones', 'Opiniones'], ['encuesta', 'Encuesta']], vista, elegirVista));
      selector.appendChild(interruptorPrueba(pintarZona, vista === 'encuesta' ? 'Incluir pruebas' : null));
    }
    pintarSelector();
    vaciar(c).appendChild(selector); c.appendChild(zona);
    pintarZona();
  };

  function nombreEstadoReporte(e) { return (ESTADOS_REPORTE.filter(function (x) { return x[0] === e; })[0] || [0, bonito(e)])[1]; }
  /* Reportes de alguien que todavía no había entrado: persona.id y persona.nombre vienen nulos. */
  function sinSesion(r) { return !r.persona || (!r.persona.id && !r.persona.nombre); }
  /* Solo se marca lo que no es de una persona: el error que mandó la app sola. */
  function origenDe(r) { return r.origen === 'error' ? h('span', { class: 'origen origen-error', text: 'Error de la app' }) : null; }
  function marcasReporte(r) {
    var m = [origenDe(r), r.de_prueba ? etiqueta('Prueba', 'neutro') : null].filter(Boolean);
    return m.length ? h('span', { class: 'reporte-marcas' }, m) : null;
  }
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
        h('span', { class: 'sin-sesion-linea', text: 'antes de entrar' }));
    }
    return h('span', { class: clase }, h('span', { class: 'reporte-persona-nombre', text: r.persona.nombre || 'Sin nombre' }));
  }
  /* El mismo error de la app, repetido, se junta en un solo renglón: «Pasó 12 veces · 4 personas · desde 11 dic». */
  function textoGrupo(g) {
    var ps = {};
    g.items.forEach(function (x) { ps[(x.persona && x.persona.id) || 'sin-sesion'] = 1; });
    var m = Object.keys(ps).length;
    return 'Pasó ' + g.items.length + ' veces · ' + (m === 1 ? '1 persona' : m + ' personas') + ' · desde ' + diaCorto(g.desde);
  }
  function agruparReportes(d) {
    var filas = d.filas || [], grupos = [], porClave = {};
    filas.forEach(function (r) {
      var k = r.origen === 'error' ? 'e|' + r.estado + '|' + (r.de_prueba ? 1 : 0) + '|' + loQueDice(r) : null;
      if (k && porClave[k]) {
        var g0 = porClave[k];
        g0.items.push(r); g0.ids.push(r.id);
        if (r.creado < g0.desde) { g0.desde = r.creado; }
        return;
      }
      var g = { r: r, items: [r], ids: [r.id], desde: r.creado };
      if (k) { porClave[k] = g; }
      grupos.push(g);
    });
    return { filas: grupos, total: d.total, consumidas: filas.length };
  }

  function reportesLista(c, vivo, sub) {
    var deepId = sub && sub.t === 'reporte' ? sub.id : null;
    var estado = deepId ? null : 'abierto', elegidoId = null, cuentas = {};
    var editar = nivelDe('reportes') >= 2;
    var filtros = h('div', { class: 'filtros-caja' });
    function fijarHash(id) {
      var s2 = id ? { t: 'reporte', id: id } : null;
      var d = hashDe('reportes', s2);
      if (location.hash !== d) { history.replaceState(history.state, '', d); }
      claveActual = d; rutaActual = { sec: 'reportes', sub: s2 };
    }
    function elegirFiltro(e) { estado = e; elegidoId = null; deepId = null; fijarHash(null); pintar(); }
    function pintarFiltros() {
      vaciar(filtros);
      var seg = h('div', { class: 'filtros', role: 'group', 'aria-label': '¿Qué reportes ver?' });
      var sel = h('select', { class: 'filtros-select', 'aria-label': '¿Qué reportes ver?' });
      FILTROS_REPORTE.forEach(function (f) {
        var n = f[0] && cuentas[f[0]] !== undefined ? cuentas[f[0]] : null;
        seg.appendChild(h('button', { type: 'button', 'aria-pressed': f[0] === estado ? 'true' : 'false', on: { click: function () { elegirFiltro(f[0]); } } },
          f[1], n !== null ? h('span', { class: 'filtro-cuenta', text: num(n) }) : null));
        sel.appendChild(h('option', { value: f[0] || 'todos', text: f[1] + (n !== null ? ' (' + num(n) + ')' : '') }));
      });
      sel.value = estado || 'todos';
      sel.addEventListener('change', function () { elegirFiltro(sel.value === 'todos' ? null : sel.value); });
      filtros.appendChild(seg); filtros.appendChild(sel);
    }
    /* Cuántos hay en cada estado (p_limite 1). */
    function contar() {
      return Promise.all(ESTADOS_REPORTE.map(function (e) {
        return rpc('admin_reportes', { p_estado: e[0], p_limite: 1, p_desde: 0, p_sin_prueba: !conPrueba }).then(function (d) { cuentas[e[0]] = (d && d.total) | 0; }, function () {});
      })).then(function () {
        if (!vivo()) { return; }
        pintarFiltros();
        if (cuentas.abierto !== undefined && !conPrueba) { marcarAbiertos(cuentas.abierto); }
      });
    }
    function pedirPagina(desde) {
      var args = { p_estado: estado, p_limite: 50, p_desde: desde, p_sin_prueba: !conPrueba };
      if (!deepId) { return rpc('admin_reportes', args).then(agruparReportes); }
      /* Vínculo directo a un reporte: se piden páginas hasta que aparece. */
      var acum = [];
      function sig(d0) {
        return rpc('admin_reportes', { p_estado: estado, p_limite: 50, p_desde: d0, p_sin_prueba: !conPrueba }).then(function (d) {
          var fs = d.filas || [], total = d.total | 0;
          acum = acum.concat(fs);
          var hallado = fs.some(function (x) { return String(x.id) === String(deepId); });
          var nuevo = d0 + fs.length;
          if (!hallado && fs.length && nuevo < total) { return sig(nuevo); }
          return { filas: acum, total: total };
        });
      }
      return sig(desde).then(agruparReportes);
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
      function elegir(g, fila, usuario) {
        elegidoId = g.r.id;
        Array.prototype.forEach.call(lista.querySelectorAll('.reporte'), function (b) { b.setAttribute('aria-pressed', b === fila ? 'true' : 'false'); });
        if (usuario) { fijarHash(g.r.id); }
        var nueva = fichaReporte(g, editar, recargar, function () { verFicha(g); });
        if (ficha && ficha.parentNode) { ficha.parentNode.removeChild(ficha); }
        ficha = nueva; filaElegida = fila;
        colocar();
      }
      var f = FILTROS_REPORTE.filter(function (x) { return x[0] === estado; })[0];
      listaPaginada(lista, {
        columnas: estado === null ? ['Fecha', 'Persona', '¿Qué dice?', 'Estado'] : ['Fecha', 'Persona', '¿Qué dice?'],
        clase: 't-reportes' + (estado === null ? ' con-estado' : ''),
        vacioGrande: function () {
          return vacioGrande(estado ? 'No hay reportes ' + f[2] + '.' : 'Todavía no hay reportes.',
            estado === 'abierto' ? 'Cuando alguien escriba desde «Reportar un problema», aparece aquí.' : null, 'reportes');
        },
        pie: function (desde, total) { return num(desde) + ' de ' + num(total) + ' ' + (estado ? f[2] : (total === 1 ? 'reporte' : 'reportes')) + '.'; },
        pedir: pedirPagina,
        fila: function (g) {
          var r = g.r;
          var partes = [diaYHora(r.creado), quienReporta(r, 'reporte-persona'),
            h('span', { class: 'reporte-texto' }, h('span', { class: 'reporte-linea', text: loQueDice(r) }),
              g.items.length > 1 ? h('span', { class: 'reporte-grupo', text: textoGrupo(g) }) : null, marcasReporte(r))];
          if (estado === null) { partes.push(h('span', { class: 'reporte-estado', text: nombreEstadoReporte(r.estado) })); }
          var fila = h('button', { type: 'button', class: 'fila reporte', 'aria-pressed': 'false', on: { click: function () { elegir(g, fila, true); } } }, partes);
          porId[r.id] = fila;
          return fila;
        },
        alCargar: function (filas) {
          var g = null;
          if (deepId) {
            g = filas.filter(function (x) { return x.ids.some(function (i) { return String(i) === String(deepId); }); })[0];
            deepId = null;
            if (g) { elegir(g, porId[g.r.id], false); porId[g.r.id].scrollIntoView({ block: 'center' }); }
            else { aviso('Ese reporte ya no está en la lista.'); }
            return;
          }
          /* En la computadora queda elegido el primero; en el teléfono no se abre nada solo. */
          g = filas.filter(function (x) { return x.r.id === elegidoId; })[0] || (ANCHO.matches ? filas[0] : null);
          if (g) { elegir(g, porId[g.r.id], false); }
        }
      });
    }
    function recargar() { contar(); pintar(); }
    function verFicha(g) {
      irRuta('personas', { t: 'persona', id: g.r.persona.id }, { volver: 'Volver a Reportes' });
    }
    contar();
    pintar();
  }

  /* Detalle técnico: letra fija, respeta los saltos de línea, siempre como texto. Abierto si es corto. */
  function detalleTecnico(d) {
    var t = d === null || d === undefined ? '' : String(d);
    if (!t.trim()) { return null; }
    var corto = t.length <= 400 && t.split('\n').length <= 6;
    return h('details', { class: 'reporte-detalle', open: corto }, h('summary', { text: 'Detalle técnico' }), h('pre', { text: t }));
  }
  /* Copia al portapapeles. Si el navegador no deja, el texto sale en un cuadro para seleccionarlo y copiarlo a mano. */
  function copiarTexto(texto, okMsg, lugar) {
    var viejo = lugar && lugar.querySelector('.copia-caja');
    if (viejo) { viejo.parentNode.removeChild(viejo); }
    function aMano() {
      if (!lugar) { aviso('No pude copiar.', true); return; }
      var area = h('textarea', { class: 'copia-texto', readonly: true, rows: 6, 'aria-label': 'Texto para copiar' });
      area.value = texto;
      lugar.appendChild(h('div', { class: 'copia-caja' }, h('p', { class: 'ayuda', text: 'Tu navegador no me dejó copiar. Selecciona el texto y cópialo.' }), area));
      area.focus(); area.select();
    }
    var listo = null;
    try { listo = navigator.clipboard && navigator.clipboard.writeText ? navigator.clipboard.writeText(texto) : null; } catch (e) { listo = null; }
    if (!listo) { aMano(); return; }
    listo.then(function () { aviso(okMsg); }, aMano);
  }
  /* Lo que se le pasa a Claude para que revise un reporte: nunca nombre, correo ni teléfono (solo «con sesión» o «sin sesión»). */
  function textoParaClaude(r) {
    var anonimo = sinSesion(r);
    var tipo = r.origen === 'error' ? 'Error que mandó la app' : 'Lo escribió una persona';
    var momento = r.momento ? bonito(r.momento) : (anonimo ? 'antes de entrar' : 'con sesión');
    var detalle = r.detalle === null || r.detalle === undefined || !String(r.detalle).trim() ? 'ninguno' : String(r.detalle);
    return ['Reporte de MiSan para revisar',
      'Tipo: ' + tipo + (r.de_prueba ? ' (cuenta de prueba)' : ''),
      'Fecha: ' + fecha(r.creado, true).replace(/\u00a0/g, ' '),
      'Momento: ' + momento,
      'Pantalla: ' + (r.pantalla || '—'),
      'Versión: ' + (r.version || '—'),
      'Estado: ' + nombreEstadoReporte(r.estado),
      'Mensaje: ' + (loQueDice(r) || '—'),
      'Detalle técnico:',
      detalle,
      'Nota interna: ' + (r.nota_interna ? r.nota_interna : 'ninguna'),
      '',
      'Por favor: dime la causa más probable, si parece ya resuelto y qué habría que cambiar.'].join('\n');
  }
  function botonCopiarClaude(r, lugar) {
    return h('button', { type: 'button', class: 'btn btn-secundario btn-alto btn-copiar-claude', text: 'Copiar para Claude',
      on: { click: function () { copiarTexto(textoParaClaude(r), 'Copiado. Pégalo en tu conversación con Claude.', lugar); } } });
  }
  function marcarReportes(ids, estado) {
    return ids.length > 1 ? rpc('admin_reportes_marcar_varios', { p_ids: ids, p_estado: estado })
      : rpc('admin_reporte_marcar', { p_id: ids[0], p_estado: estado, p_nota: null });
  }
  /* g = un reporte, o varios iguales juntos: el estado se aplica a todos. */
  function fichaReporte(g, editar, recargar, verFicha) {
    var r = g.r, n = g.items.length;
    var anonimo = sinSesion(r);
    var nombre = anonimo ? 'Sin sesión' : (r.persona.nombre || 'Sin nombre');
    var puedeVer = !anonimo && r.persona.id && nivelDe('personas') >= 1;
    var botonFicha = puedeVer ? h('button', { type: 'button', class: 'btn btn-secundario btn-alto', on: { click: verFicha } }, icono('persona', 18), 'Ver su ficha') : null;
    var art = h('article', { class: 'ficha reporte-ficha', 'aria-label': 'Reporte elegido' },
      h('div', { class: 'reporte-quien' },
        anonimo ? h('span', { class: 'avatar avatar-neutro', 'aria-hidden': 'true' }, icono('persona', 22))
          : h('span', { class: 'avatar avatar-oro', 'aria-hidden': 'true', text: iniciales(nombre) }),
        h('div', { class: 'ficha-cab-texto' }, h('p', { class: 'reporte-nombre' }, nombre),
          h('p', { class: 'reporte-cuando' }, anonimo ? 'antes de entrar · ' : '', fecha(r.creado, true)))),
      marcasReporte(r),
      h('p', { class: 'reporte-texto', text: loQueDice(r) }),
      n > 1 ? h('p', { class: 'reporte-grupo', text: textoGrupo(g) }) : null,
      detalleTecnico(r.detalle),
      h('p', { class: 'reporte-donde', text: 'Pantalla: ' + (r.pantalla ? bonito(r.pantalla) : '—') + ' · Versión ' + (r.version || '—') }));
    if (!editar) {
      art.appendChild(h('p', { class: 'rotulo', text: 'Estado' }));
      art.appendChild(h('p', { class: 'estado-solo', text: nombreEstadoReporte(r.estado) }));
      if (r.nota_interna) {
        art.appendChild(h('p', { class: 'rotulo' }, 'Nota interna ', h('span', { text: '(solo la ve el equipo)' })));
        art.appendChild(h('p', { class: 'nota-interna', text: r.nota_interna }));
      }
      art.appendChild(h('div', { class: 'reporte-botones' }, botonCopiarClaude(r, art), botonFicha));
      return art;
    }
    /* El estado se aplica al tocarlo y se puede deshacer. El select es el control real (teclado y lector); los botones solo lo manejan con el dedo. */
    var idSel = 'rep-estado-' + r.id, idNota = 'rep-nota-' + r.id;
    var sel = h('select', { id: idSel, class: 'oculto-visual', 'aria-label': 'Nuevo estado' }, ESTADOS_REPORTE.map(function (e) { return h('option', { value: e[0], text: e[1] }); }));
    sel.value = r.estado;
    var segmento = h('div', { class: 'segmento', 'aria-hidden': 'true' });
    function marcarSegmento() {
      Array.prototype.forEach.call(segmento.children, function (b) { b.setAttribute('aria-pressed', b.getAttribute('data-valor') === sel.value ? 'true' : 'false'); });
    }
    function deshacer(previos) {
      var por = {};
      previos.forEach(function (p) { (por[p.estado] = por[p.estado] || []).push(p.id); });
      Promise.all(Object.keys(por).map(function (e) { return marcarReportes(por[e], e); }))
        .then(function () { aviso('Listo. Volvió a como estaba.'); recargar(); })
        .catch(function (e) { errorEn(null, e); });
    }
    function aplicar(nuevo) {
      if (nuevo === r.estado) { return; }
      var previos = g.items.map(function (x) { return { id: x.id, estado: x.estado }; });
      marcarReportes(g.ids, nuevo).then(function () {
        var nom = nombreEstadoReporte(nuevo).toLowerCase();
        aviso(n > 1 ? n + ' reportes marcados como ' + nom : 'Marcado como ' + nom, false, { texto: 'Deshacer', alPulsar: function () { deshacer(previos); } });
        recargar();
      }).catch(function (e) { sel.value = r.estado; marcarSegmento(); errorEn(null, e); });
    }
    ESTADOS_REPORTE.forEach(function (e) {
      segmento.appendChild(h('button', { type: 'button', tabindex: '-1', 'data-valor': e[0], text: e[1], on: { click: function () { sel.value = e[0]; marcarSegmento(); aplicar(e[0]); } } }));
    });
    sel.addEventListener('change', function () { marcarSegmento(); aplicar(sel.value); });
    marcarSegmento();
    art.appendChild(h('div', { class: 'reporte-estado-caja' }, h('label', { class: 'rotulo', for: idSel, text: n > 1 ? 'Estado de los ' + n + ' reportes' : 'Estado' }), sel, segmento));

    var nota = h('textarea', { id: idNota, 'aria-label': 'Nota interna', maxlength: 2000, rows: 3 }); nota.value = r.nota_interna || '';
    var bn = h('button', { type: 'submit', class: 'btn btn-secundario btn-alto', text: 'Guardar nota', disabled: true });
    nota.addEventListener('input', function () { bn.disabled = nota.value.trim() === (r.nota_interna || ''); });
    art.appendChild(h('form', { on: { submit: function (ev) {
      ev.preventDefault(); bn.disabled = true;
      /* '' borra la nota; null la dejaría como está */
      rpc('admin_reporte_marcar', { p_id: r.id, p_estado: r.estado, p_nota: nota.value.trim() })
        .then(function () { aviso(nota.value.trim() ? 'Nota guardada.' : 'Nota borrada.'); recargar(); })
        .catch(function (e) { errorEn(null, e); bn.disabled = false; });
    } } },
      h('label', { class: 'rotulo', for: idNota }, 'Nota interna ', h('span', { text: '(solo la ve el equipo)' })), nota,
      h('div', { class: 'reporte-botones' }, bn, botonCopiarClaude(r, art), botonFicha)));
    return art;
  }

  /* ---------- Encuesta (lo que contestó la gente en misan.do/encuesta) ---------- */
  var PERSONAS_ENC = [['1-5', 'Hasta 5'], ['6-10', 'De 6 a 10'], ['11-15', 'De 11 a 15'], ['16-20', 'De 16 a 20'], ['21+', 'Más de 20']];
  var FRECUENCIA_ENC = [['semanal', 'Semanal'], ['quincenal', 'Quincenal'], ['mensual', 'Mensual'], ['otra', 'Otra']];
  /* id, título, ¿se podía marcar más de una?, [código, etiqueta]. p11 (el precio) va en su propio bloque. */
  var PREGUNTAS_ENC = [
    { id: 'p2', t: '¿De cuántas personas son los sanes?', e: PERSONAS_ENC },
    { id: 'p3', t: '¿Cada cuánto se paga?', e: FRECUENCIA_ENC },
    { id: 'p1', t: '¿Organiza o participa?', e: [['organizo', 'Organiza'], ['participo', 'Participa'], ['ambos', 'Las dos'], ['nunca_si', 'Nunca, pero le gustaría'], ['nunca_tal_vez', 'Nunca, tal vez'], ['nunca_no', 'Nunca y no le interesa'], ['nunca', 'Nunca (sin terminar)']] },
    { id: 'p4', t: '¿De cuánto es la cuota?', e: [['-1000', 'Menos de RD$1,000'], ['1000-2999', 'RD$1,000 a 2,999'], ['3000-5999', 'RD$3,000 a 5,999'], ['6000-9999', 'RD$6,000 a 9,999'], ['10000+', 'RD$10,000 o más']] },
    { id: 'p5', t: '¿En qué moneda?', e: [['pesos', 'Pesos'], ['dolares', 'Dólares'], ['ambas', 'Las dos']] },
    { id: 'p6', t: '¿Cuánto dura el san?', e: [['-3m', 'Menos de 3 meses'], ['3-6m', '3 a 6 meses'], ['7-12m', '7 a 12 meses'], ['12m+', 'Más de un año']] },
    { id: 'p7', t: '¿Cuántos sanes al año?', e: [['1', 'Uno'], ['2', 'Dos'], ['3+', 'Tres o más'], ['seguido', 'Uno tras otro']] },
    { id: 'p8', t: '¿Cómo llevan las cuentas?', multi: true, e: [['libreta', 'Libreta'], ['excel', 'Excel'], ['whatsapp', 'WhatsApp'], ['memoria', 'De memoria'], ['app', 'Una app'], ['otro', 'Otra forma']] },
    { id: 'p9', t: '¿Qué les da dolor de cabeza?', multi: true, e: [['atrasos', 'Cobrar atrasos'], ['fechas', 'Recordar fechas'], ['cuadre', 'Cuadrar cuentas'], ['confianza', 'Confianza'], ['nada', 'Nada']] },
    { id: 'p10', t: '¿Se cobra comisión?', e: [['si', 'Sí'], ['no', 'No'], ['a_veces', 'A veces'], ['no_se', 'No sabe']] },
    { id: 'p12', t: '¿Qué teléfono usan?', e: [['iphone', 'iPhone'], ['android', 'Android'], ['otro', 'Otro']] }
  ];
  /* «AAAA-MM-DD» como día de aquí (sin que la zona horaria lo corra un día) */
  function diaEnc(s) {
    var p = String(s || '').slice(0, 10).split('-');
    if (p.length !== 3) { return String(s || '—'); }
    return new Date(+p[0], +p[1] - 1, +p[2]).toLocaleDateString('es-DO', { day: 'numeric', month: 'short' }).replace(/\.$/, '');
  }
  var PRECIOS_ENC = ['125', '150', '199'];
  var estEnc = { confirmadas: false, grupo: 'todos' };
  var LIMITE_NOTAS = 20;
  function pctEnc(n, total) { return total > 0 ? Math.round(n / total * 100) : 0; }
  function pctTxt(n, total) { return pctEnc(n, total) + '\u00a0%'; }
  function anchoPct(el, n, total) { el.style.width = (total > 0 ? Math.max(0, Math.min(100, n / total * 100)) : 0) + '%'; }

  /* Barras horizontales: filas = [etiqueta, cantidad]; den = sobre cuántos se saca el porcentaje. */
  function barrasEnc(filas, den, rotulo) {
    var mayor = 0;
    filas.forEach(function (f) { if (f[1] > mayor) { mayor = f[1]; } });
    var ul = h('ul', { class: 'enc-barras', 'aria-label': rotulo });
    filas.forEach(function (f) {
      var relleno = h('span', { class: 'enc-relleno' + (mayor > 0 && f[1] === mayor ? ' enc-mayor' : '') });
      anchoPct(relleno, f[1], den);
      ul.appendChild(h('li', { class: 'enc-fila' },
        h('span', { class: 'enc-etq', text: f[0] }),
        h('span', { class: 'enc-cant tabular' }, h('strong', { text: num(f[1]) }), ' · ' + pctTxt(f[1], den)),
        h('span', { class: 'enc-pista', 'aria-hidden': 'true' }, relleno)));
    });
    return ul;
  }
  /* Une las etiquetas conocidas (en su orden) con los códigos que lleguen y no conozcamos (se muestran tal cual). */
  function filasDe(def, mapa) {
    var vistos = {};
    var filas = def.map(function (e) { vistos[e[0]] = 1; return [e[1], mapa[e[0]] | 0]; });
    Object.keys(mapa).forEach(function (k) { if (!vistos[k] && k.charAt(0) !== '_') { filas.push([k, mapa[k] | 0]); } });
    return filas;
  }
  function bloqueTitulo(t, extra) {
    return h('h2', { class: 'enc-titulo' }, t, extra ? h('span', { class: 'enc-nota-titulo', text: ' ' + extra }) : null);
  }
  function bloquePregunta(def, mapa, d) {
    var total = 0;
    Object.keys(mapa).forEach(function (k) { if (k.charAt(0) !== '_') { total += mapa[k] | 0; } });
    /* Sobre quién se saca el %: en las de una respuesta, la suma; en las de varias, quienes contestaron (si la base lo dice) o las terminadas. */
    var den = total;
    if (def.multi) { den = Number(mapa._contestaron) > 0 ? Number(mapa._contestaron) : ((d.terminadas | 0) || (d.total | 0) || total); }
    var sec = h('section', { class: 'ficha enc-bloque', 'aria-label': def.t }, bloqueTitulo(def.t, def.multi ? '(podían marcar varias)' : null));
    if (!total) { sec.appendChild(h('p', { class: 'vacio', text: 'Sin respuestas todavía.' })); return sec; }
    sec.appendChild(barrasEnc(filasDe(def.e, mapa), den, def.t));
    return sec;
  }

  /* ¿Cuánto pagarían?: una barra apilada Sí / Tal vez / No por precio. */
  function bloquePrecio(pr) {
    var claves = PRECIOS_ENC.slice();
    Object.keys(pr).forEach(function (k) { var x = pr[k] || {}; if (claves.indexOf(k) === -1 && ((x.total | 0) > 0 || (x.si | 0) + (x.tal_vez | 0) + (x.no | 0) > 0)) { claves.push(k); } });
    claves.sort(function (a, b) { return Number(a) - Number(b); });
    var sec = h('section', { class: 'ficha enc-precio', 'aria-label': '¿Cuánto pagarían?' }, h('h2', { class: 'enc-titulo', text: '¿Cuánto pagarían?' }));
    var mejor = null;
    claves.forEach(function (k) {
      var x = pr[k] || {};
      var si = x.si | 0, tal = x.tal_vez | 0, no = x.no | 0;
      var total = x.total !== undefined && x.total !== null ? (x.total | 0) : si + tal + no;
      if (total >= 10 && (!mejor || si / total > mejor.si / mejor.total)) { mejor = { precio: k, si: si, total: total }; }
      var pista = h('div', { class: 'enc-apilada', role: 'img', 'aria-label': 'Sí ' + pctEnc(si, total) + ' %, tal vez ' + pctEnc(tal, total) + ' %, no ' + pctEnc(no, total) + ' %' });
      [['si', si], ['tal', tal], ['no', no]].forEach(function (t) {
        var tramo = h('span', { class: 'enc-tramo enc-tramo-' + t[0] }); anchoPct(tramo, t[1], total); pista.appendChild(tramo);
      });
      sec.appendChild(h('div', { class: 'enc-precio-fila' },
        h('div', { class: 'enc-precio-cab' }, h('strong', { class: 'enc-precio-monto', text: dinero(Number(k)) }), h('span', { class: 'enc-precio-n tabular', text: 'n = ' + num(total) })),
        pista,
        h('ul', { class: 'enc-leyenda' },
          h('li', { class: 'enc-ley-si' }, 'Sí ', h('strong', { class: 'tabular', text: pctTxt(si, total) })),
          h('li', { class: 'enc-ley-tal' }, 'Tal vez ', h('strong', { class: 'tabular', text: pctTxt(tal, total) })),
          h('li', { class: 'enc-ley-no' }, 'No ', h('strong', { class: 'tabular', text: pctTxt(no, total) }))),
        total < 10 ? h('p', { class: 'enc-pocas', text: 'Pocas respuestas todavía' }) : null));
    });
    if (mejor) {
      sec.appendChild(h('p', { class: 'enc-frase', text: 'Con ' + dinero(Number(mejor.precio)) + ' dijo que sí el ' + pctEnc(mejor.si, mejor.total) + ' %.' }));
    }
    return sec;
  }

  /* Personas × frecuencia: el conteo en cada celda; la mayor resaltada. */
  function bloqueCruce(cruce) {
    var mayor = 0;
    PERSONAS_ENC.forEach(function (p) { FRECUENCIA_ENC.forEach(function (f) { var n = cruce[p[0] + '|' + f[0]] | 0; if (n > mayor) { mayor = n; } }); });
    var cab = h('tr', null, h('th', { scope: 'col', class: 'enc-esq' }, h('span', { class: 'oculto-visual', text: 'Personas' })));
    FRECUENCIA_ENC.forEach(function (f) { cab.appendChild(h('th', { scope: 'col', text: f[1] })); });
    var cuerpo = h('tbody');
    PERSONAS_ENC.forEach(function (p) {
      var tr = h('tr', null, h('th', { scope: 'row', text: p[1] }));
      FRECUENCIA_ENC.forEach(function (f) {
        var n = cruce[p[0] + '|' + f[0]] | 0;
        tr.appendChild(h('td', { class: 'tabular' + (mayor > 0 && n === mayor ? ' enc-celda-mayor' : (n === 0 ? ' enc-celda-cero' : '')), text: n }));
      });
      cuerpo.appendChild(tr);
    });
    return h('section', { class: 'ficha enc-bloque', 'aria-label': 'Personas por cada cuánto se paga' },
      bloqueTitulo('Personas y cada cuánto se paga'),
      h('table', { class: 'enc-cruce' }, h('thead', null, cab), cuerpo));
  }

  function bloqueOrigenes(orig) {
    var filas = Object.keys(orig).map(function (k) { return [k, orig[k] | 0]; }).sort(function (a, b) { return b[1] - a[1]; });
    var total = filas.reduce(function (t, f) { return t + f[1]; }, 0);
    var sec = h('section', { class: 'ficha enc-bloque', 'aria-label': '¿De dónde llegaron?' }, bloqueTitulo('¿De dónde llegaron?'));
    if (!total) { sec.appendChild(h('p', { class: 'vacio', text: 'Sin datos todavía.' })); return sec; }
    sec.appendChild(barrasEnc(filas, total, '¿De dónde llegaron?'));
    return sec;
  }

  function bloquePorDia(dias) {
    var lista = dias.filter(function (x) { return x && x.dia; }).sort(function (a, b) { return String(a.dia) < String(b.dia) ? -1 : 1; }).slice(-30);
    var sec = h('section', { class: 'ficha enc-bloque', 'aria-label': 'Respuestas por día' }, bloqueTitulo('Respuestas por día'));
    if (!lista.length) { sec.appendChild(h('p', { class: 'vacio', text: 'Sin datos todavía.' })); return sec; }
    var mayor = lista.reduce(function (m, x) { return Math.max(m, x.n | 0); }, 0), mejor = lista[0];
    var grafica = h('div', { class: 'enc-dias', role: 'img', 'aria-label': 'Respuestas por día, de ' + diaEnc(lista[0].dia) + ' a ' + diaEnc(lista[lista.length - 1].dia) });
    lista.forEach(function (x) {
      if ((x.n | 0) > (mejor.n | 0)) { mejor = x; }
      var barra = h('i', { class: 'enc-dia-barra' });
      barra.style.height = (mayor ? Math.max(x.n ? 6 : 2, (x.n | 0) / mayor * 100) : 2) + '%';
      grafica.appendChild(h('span', { class: 'enc-dia', title: diaEnc(x.dia) + ': ' + (x.n | 0) }, barra));
    });
    sec.appendChild(grafica);
    sec.appendChild(h('p', { class: 'enc-dias-ejes tabular' }, h('span', { text: diaEnc(lista[0].dia) }), h('span', { text: diaEnc(lista[lista.length - 1].dia) })));
    if (mayor) { sec.appendChild(h('p', { class: 'enc-ayuda', text: 'Mejor día: ' + diaEnc(mejor.dia) + ', con ' + plural(mejor.n | 0, 'respuesta', 'respuestas') + '.' })); }
    return sec;
  }

  function bloqueNotas(notas) {
    var lista = notas.filter(function (x) { return x && String(x.nota || '').trim(); })
      .sort(function (a, b) { return (new Date(b.creada).getTime() || 0) - (new Date(a.creada).getTime() || 0); });
    var sec = h('section', { class: 'ficha enc-bloque', 'aria-label': 'Lo que escribieron' }, bloqueTitulo('Lo que escribieron'));
    if (!lista.length) { sec.appendChild(h('p', { class: 'vacio', text: 'Nadie ha escrito nada todavía.' })); return sec; }
    var caja = h('div', { class: 'enc-notas' });
    var todas = false;
    var ver = h('button', { type: 'button', class: 'btn btn-secundario btn-chico enc-ver-mas', text: 'Ver las ' + num(lista.length), on: { click: function () { todas = true; pintar(); } } });
    function pintar() {
      vaciar(caja);
      (todas ? lista : lista.slice(0, LIMITE_NOTAS)).forEach(function (x) {
        caja.appendChild(h('article', { class: 'enc-nota' }, h('p', { class: 'enc-nota-fecha', text: fecha(x.creada, true) }), h('p', { class: 'enc-nota-texto', text: String(x.nota) })));
      });
      ver.hidden = todas || lista.length <= LIMITE_NOTAS;
    }
    pintar();
    sec.appendChild(caja); sec.appendChild(ver);
    return sec;
  }

  function bloqueCorreos(d) {
    var correos = Array.isArray(d.correos) ? d.correos : [];
    var conPermiso = correos.filter(function (x) { return x && x.permiso === true; });
    var sec = h('section', { class: 'ficha enc-bloque', 'aria-label': 'Correos' }, bloqueTitulo('Correos'));
    var nCorreos = d.con_correo !== undefined && d.con_correo !== null ? d.con_correo | 0 : correos.length;
    var nPermiso = d.con_permiso !== undefined && d.con_permiso !== null ? d.con_permiso | 0 : conPermiso.length;
    sec.appendChild(h('p', { class: 'enc-ayuda enc-correos-cuenta', text: plural(nCorreos, 'correo', 'correos') + ' · ' + num(nPermiso) + ' con permiso para escribirles' }));
    if (nivelDe('personas') < 1) { return sec; }   /* sin acceso a Personas no se ve ningún correo, solo los conteos */
    if (!correos.length) { sec.appendChild(h('p', { class: 'vacio', text: 'Nadie ha dejado su correo todavía.' })); return sec; }
    var lugar = h('div', { class: 'enc-copia-lugar' });
    sec.appendChild(h('div', { class: 'enc-correos-acciones' },
      h('button', { type: 'button', class: 'btn btn-secundario btn-alto', text: 'Copiar los correos con permiso', disabled: !conPermiso.length,
        on: { click: function () {
          var texto = conPermiso.map(function (x) { return x.correo; }).join(', ');
          copiarTexto(texto, 'Copiado. ' + plural(conPermiso.length, 'correo', 'correos') + '.', lugar);
        } } }),
      h('p', { class: 'enc-ayuda', text: 'Solo puedes escribirle a quien dio permiso.' })));
    sec.appendChild(lugar);
    var ul = h('ul', { class: 'enc-correos' });
    correos.forEach(function (x) {
      var ok = x.permiso === true;
      ul.appendChild(h('li', { class: 'enc-correo' },
        h('span', { class: 'enc-correo-dir', text: x.correo || '—' }),
        h('span', { class: 'enc-correo-fecha', text: fecha(x.creada, true) }),
        h('span', { class: 'enc-correo-marca ' + (ok ? 'si' : 'no'), text: ok ? 'Pidió que le escriban' : 'Sin permiso para escribirle' })));
    });
    sec.appendChild(ul);
    return sec;
  }

  function resumenEnc(d) {
    var total = d.total | 0, term = d.terminadas | 0;
    function tarjeta(valor, rotulo, sub, clase) {
      return h('div', { class: 'enc-tarjeta ' + (clase || '') }, h('p', { class: 'enc-valor tabular', text: valor }), h('p', { class: 'enc-rotulo', text: rotulo }), sub ? h('p', { class: 'enc-sub', text: sub }) : null);
    }
    var caja = h('div', { class: 'enc-resumen' },
      h('div', { class: 'enc-cifras', role: 'group', 'aria-label': 'Resumen de la encuesta' },
        tarjeta(num(total), 'Respuestas', null, 'enc-tarjeta-grande'),
        tarjeta(num(term), 'Terminadas', pctEnc(term, total) + '\u00a0% de las respuestas'),
        tarjeta(num(d.con_correo | 0), 'Con correo'),
        tarjeta(num(d.con_permiso | 0), 'Con permiso para escribirles'),
        tarjeta(num(d.ultimos_7_dias | 0), 'Últimos 7 días')));
    var partes = [];
    if ((d.repetidas_quitadas | 0) > 0) { partes.push('Se quitaron ' + num(d.repetidas_quitadas | 0) + ' repetidas por correo'); }
    if ((d.de_prueba | 0) > 0 && !conPrueba) { partes.push(num(d.de_prueba | 0) + ' de prueba sin contar'); }
    if (partes.length) { caja.appendChild(h('p', { class: 'enc-tenue', text: partes.join(' · ') })); }
    return caja;
  }

  function pintarEncuesta(destino, d) {
    if (!(d.total | 0)) {
      destino.appendChild(h('div', { class: 'vacio-grande enc-vacio' },
        h('p', { text: 'Todavía no hay respuestas. Comparte misan.do/encuesta.' }),
        h('button', { type: 'button', class: 'btn btn-principal btn-alto', text: 'Copiar el enlace',
          on: { click: function () { copiarTexto('misan.do/encuesta', 'Enlace copiado.', destino.querySelector('.enc-vacio')); } } })));
      return;
    }
    var pr = d.preguntas || {};
    destino.appendChild(resumenEnc(d));
    destino.appendChild(bloquePrecio(d.precio || {}));
    var cruceYa = false;
    PREGUNTAS_ENC.forEach(function (def) {
      destino.appendChild(bloquePregunta(def, pr[def.id] || {}, d));
      if (def.id === 'p3' && !cruceYa) { cruceYa = true; destino.appendChild(bloqueCruce(d.cruce_personas_frecuencia || {})); }
    });
    destino.appendChild(bloqueOrigenes(d.origenes || {}));
    destino.appendChild(bloquePorDia(d.por_dia || []));
    destino.appendChild(bloqueNotas(d.notas || []));
    destino.appendChild(bloqueCorreos(d));
  }

  function encuesta(c, vivo) {
    var filtros = h('div', { class: 'enc-filtros' });
    var cuerpo = h('div', { class: 'enc-cuerpo' });
    var pedida = 0;
    function segmento(rotulo, opciones, valor, alElegir) {
      var seg = h('div', { class: 'segmento enc-segmento', role: 'group', 'aria-label': rotulo });
      opciones.forEach(function (o) {
        seg.appendChild(h('button', { type: 'button', 'aria-pressed': o[0] === valor ? 'true' : 'false', text: o[1], on: { click: function () { if (o[0] !== valor) { alElegir(o[0]); } } } }));
      });
      return seg;
    }
    function pintarFiltros() {
      vaciar(filtros);
      filtros.appendChild(segmento('¿Qué respuestas contar?', [[false, 'Todas'], [true, 'Solo con correo confirmado']], estEnc.confirmadas, function (v) { estEnc.confirmadas = v; pintarFiltros(); cargar(); }));
      filtros.appendChild(segmento('¿De quién?', [['todos', 'Todos'], ['con_san', 'Con san'], ['sin_san', 'Sin san todavía']], estEnc.grupo, function (v) { estEnc.grupo = v; pintarFiltros(); cargar(); }));
    }
    function cargar() {
      var mia = ++pedida;
      vaciar(cuerpo).appendChild(esqueleto());
      rpc('admin_encuesta', { p_con_notas: true, p_solo_confirmadas: estEnc.confirmadas, p_grupo: estEnc.grupo, p_con_prueba: conPrueba }).then(function (d) {
        if (!vivo() || mia !== pedida) { return; }
        pintarEncuesta(vaciar(cuerpo), d && typeof d === 'object' ? d : {});
      }).catch(function (e) {
        if (!vivo() || mia !== pedida) { return; }
        vaciar(cuerpo);
        var f = errorEn(cuerpo, e);
        if (f) { cuerpo.appendChild(h('button', { type: 'button', class: 'btn btn-secundario btn-alto enc-reintentar', text: 'Reintentar', on: { click: cargar } })); }
      });
    }
    pintarFiltros();
    c.appendChild(filtros); c.appendChild(cuerpo);
    cargar();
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
    lugar.appendChild(h('section', { class: 'ficha opiniones-resumen', 'aria-label': 'Resumen de opiniones' },
      h('div', { class: 'opiniones-nota' },
        h('p', { class: 'nota-rotulo', text: 'Promedio' }),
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

  /* ---------- Bitácora y versiones ---------- */
  var ACCIONES = {
    ver_persona: 'Vio la ficha de una persona', ver_san: 'Vio la ficha de un san', san_plus: 'Cambió el Plus de un san',
    reporte_marcar: 'Marcó un reporte', reporte_marcar_varios: 'Marcó varios reportes', acceso_poner: 'Dio o cambió un acceso', acceso_quitar: 'Quitó un acceso',
    avisos_guardar: 'Cambió un ajuste de Avisos', buscar_correo: 'Buscó a una persona por su correo', buscar_telefono: 'Buscó a una persona por su teléfono'
  };
  var AJUSTES_AVISOS = { wa_tope_diario: 'el tope de mensajes al día', wa_tope_destino: 'el tope por persona', wa_numero_publico: 'el número de WhatsApp de MiSan' };
  function entre(nombre) { return nombre ? '«' + nombre + '»' : null; }
  /* Una frase corriente por cada cosa que se hizo; el JSON solo queda para lo que no se conoce. */
  function fraseBitacora(f) {
    var d = (f.datos && typeof f.datos === 'object') ? f.datos : {}, nom = f.objetivo_nombre || null;
    switch (f.accion) {
      case 'avisos_guardar':
        if (f.objetivo === 'wa_pausado') { return d.despues === 'si' ? 'Pausó los envíos de WhatsApp' : 'Reanudó los envíos de WhatsApp'; }
        if (f.objetivo === 'wa_gratis_hasta') { return d.despues ? 'Puso el periodo gratis hasta el ' + fechaDia(d.despues) : 'Quitó el periodo gratis'; }
        if (AJUSTES_AVISOS[f.objetivo]) {
          return 'Cambió ' + AJUSTES_AVISOS[f.objetivo] + (d.despues !== null && d.despues !== undefined ? (d.antes ? ' de ' + d.antes : '') + ' a ' + d.despues : ': lo dejó vacío');
        }
        return null;
      case 'san_plus':
        return d.activo ? 'Activó Plus' + (d.hasta ? ' hasta el ' + fechaDia(d.hasta) : ' sin fecha de fin') + ' en ' + (entre(nom) || 'un san')
          : 'Quitó Plus a ' + (entre(nom) || 'un san');
      case 'reporte_marcar':
        return 'Marcó un reporte como ' + nombreEstadoReporte(d.estado).toLowerCase() + (d.con_nota ? ' y le dejó una nota' : '');
      case 'reporte_marcar_varios':
        return 'Marcó ' + plural(d.cantidad | 0, 'reporte', 'reportes') + ' como ' + nombreEstadoReporte(d.estado).toLowerCase();
      case 'acceso_poner':
        return d.antes ? 'Cambió el acceso de ' + (nom || 'alguien') + ': de ' + nombreRol(d.antes) + ' a ' + nombreRol(d.rol)
          : 'Dio acceso de ' + nombreRol(d.rol) + ' a ' + (nom || 'alguien');
      case 'acceso_quitar':
        return 'Quitó el acceso a ' + (nom || 'alguien') + (d.rol ? ' (era ' + nombreRol(d.rol) + ')' : '');
      case 'ver_persona': return 'Vio la ficha de ' + (nom || 'una persona');
      case 'ver_san': return 'Vio la ficha del san ' + (entre(nom) || '');
      case 'buscar_correo': return 'Buscó a una persona por su correo' + (d.correo ? ' (' + d.correo + ')' : '');
      case 'buscar_telefono': return 'Buscó a una persona por su teléfono' + (d.telefono ? ' (' + d.telefono + ')' : '');
    }
    return null;
  }
  RENDER.bitacora = function (c, vivo, cab, sub) {
    var tab = sub && sub.t === 'versiones' ? 'versiones' : 'bitacora';
    c.appendChild(pestanas([['bitacora', 'Bitácora'], ['versiones', 'Versiones']], tab, function (t) {
      if (t !== tab) { irRuta('bitacora', t === 'versiones' ? { t: 'versiones' } : null, { reemplazar: true }); }
    }));
    var zona = h('div'); c.appendChild(zona);
    if (tab === 'bitacora') {
      zona.appendChild(h('p', { class: 'sub', text: 'Quién hizo qué. Solo se puede añadir; nadie puede borrar ni cambiar lo escrito.' }));
      var z2 = h('div'); zona.appendChild(z2);
      return listaPaginada(z2, {
        columnas: ['Fecha', '¿Quién?', '¿Qué hizo?', 'Sección'], clase: 't-bitacora',
        vacio: 'Todavía no hay movimientos.',
        pedir: function (d) { return rpc('admin_bitacora', { p_limite: 100, p_desde: d }); },
        fila: function (f) {
          var frase = fraseBitacora(f);
          var tieneDatos = !frase && f.datos && typeof f.datos === 'object' && Object.keys(f.datos).length;
          return h('div', { class: 'fila' },
            diaYHora(f.cuando),
            celda(f.quien_nombre || 'Alguien', null, 'fila-titulo'),
            h('div', { class: 'celda-principal celda-ancha' }, h('span', { text: frase || ACCIONES[f.accion] || bonito(f.accion) }),
              !frase && f.objetivo ? h('span', { class: 'fila-meta', text: f.objetivo }) : null,
              tieneDatos ? h('details', { class: 'det' }, h('summary', { text: 'Ver detalle' }), h('pre', { text: JSON.stringify(f.datos, null, 2) })) : null),
            celda(f.seccion ? (NOMBRE_SECCION[f.seccion] || bonito(f.seccion)) : '', 'Sección'));
        }
      });
    }
    zona.appendChild(esqueleto());
    return rpc('admin_versiones').then(function (d) {
      if (!vivo()) { return; }
      vaciar(zona);
      var lp = (d.publicaciones || []).map(function (p) {
        return h('div', { class: 'fila' }, h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: PIEZAS[p.pieza] || bonito(p.pieza) })),
          celda(p.version, 'Versión', 'celda-num'),
          h('span', { class: 'celda' }, h('span', { text: fecha(p.cuando, true) }), h('span', { class: 'fila-meta', text: 'código ' + codigoCorto(p.sha) })));
      });
      zona.appendChild(h('div', { class: 'bloque' }, titulo('Publicaciones'), lp.length ? tabla('t-publicaciones', ['Pieza', 'Versión', 'Publicada'], lp) : h('p', { class: 'vacio', text: 'Todavía no hay publicaciones anotadas.' })));
      var lm = (d.migraciones || []).map(function (m) {
        return h('div', { class: 'fila' }, h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: m.nombre ? bonito(m.nombre) : versionLegible(m.version) })),
          celda(versionLegible(m.version), '¿Cuándo?', 'fila-meta'));
      });
      zona.appendChild(h('div', { class: 'bloque' }, titulo('Cambios a la base de datos'), lm.length ? tabla('t-migraciones', ['Cambio', '¿Cuándo?'], lm) : h('p', { class: 'vacio', text: 'No hay cambios anotados.' })));
    }).catch(function (e) { vaciar(zona); errorEn(zona, e); });
  };

  /* ---------- Errores de la app y Visitas ---------- */
  /* ÚNICO ADAPTADOR: aquí se traduce lo que devuelve el servidor a lo que pintan las dos secciones.
     Si cambia la forma del JSON, solo se toca esto. */
  var ADAPTADOR = {
    errores: function (d) {
      return ((d && (d.filas || d.errores)) || []).map(function (e) {
        return { mensaje: String(e.mensaje || 'Sin mensaje'), pila: String(e.pila || ''), version: String(e.version || '—'), plataforma: String(e.plataforma || '—'),
          ruta: String(e.ruta || '—'), veces: +e.veces || 0, cuentas: +e.personas || 0, primera: e.primera, ultima: e.ultima };
      }).sort(function (a, b) { return (new Date(b.ultima).getTime() || 0) - (new Date(a.ultima).getTime() || 0); });
    },
    visitas: function (d) {
      d = d || {};
      return {
        dias: (d.por_dia || d.dias || []).map(function (x) { return { dia: String(x.dia || '').slice(0, 10), sitio: String(x.sitio || ''), visitas: +x.visitas || 0, personas: +x.personas || 0 }; }),
        rutas: (d.rutas || []).map(function (x) { return { sitio: String(x.sitio || ''), ruta: String(x.ruta || '—'), visitas: +x.visitas || 0 }; }),
        origenes: (d.origenes || []).map(function (x) { return { origen: String(x.origen || 'Directo o sin dato'), visitas: +x.visitas || 0 }; })
      };
    }
  };
  var diasElegidos = { errores: 7, visitas: 30 };
  var SITIOS = [['portada', 'Portada'], ['app', 'App']];
  var TOPE_FILAS = 10;

  /* Selector de periodo + zona que se recarga. Sin función en el servidor, la sección lo dice y el resto del panel sigue igual. */
  function porPeriodo(c, vivo, o) {
    var selector = h('div', { class: 'segmento periodo', role: 'group', 'aria-label': '¿Cuántos días?' });
    var zona = h('div', { class: 'bloque zona-periodo' });
    var pedido = 0;
    o.periodos.forEach(function (n) {
      selector.appendChild(h('button', { type: 'button', 'data-dias': n, text: n === 1 ? '1 día' : n + ' días', on: { click: function () {
        if (diasElegidos[o.id] !== n) { diasElegidos[o.id] = n; cargar(); }
      } } }));
    });
    agregar(vaciar(c), [selector, o.nota ? h('p', { class: 'nota-fija', text: o.nota }) : null, zona]);
    function cargar() {
      var mio = ++pedido, dias = diasElegidos[o.id];
      Array.prototype.forEach.call(selector.children, function (b) { b.setAttribute('aria-pressed', +b.getAttribute('data-dias') === dias ? 'true' : 'false'); });
      agregar(vaciar(zona), esqueleto());
      return rpc(o.funcion, { p_dias: dias }).then(function (d) {
        if (!vivo() || mio !== pedido) { return; }
        o.pintar(vaciar(zona), ADAPTADOR[o.id](d), dias);
      }).catch(function (e) {
        if (!vivo() || mio !== pedido) { return; }
        vaciar(zona);
        if (e.codigo === 'no_disponible') { selector.hidden = true; zona.appendChild(vacioGrande(e.mensaje, null, o.id)); return; }
        errorEn(zona, e);
      });
    }
    return cargar();
  }

  function momento(iso, rotulo) {
    return h('span', { class: 'celda celda-num' }, h('span', { class: 'rot', text: rotulo + ': ' }), cuando(iso));
  }
  function pintarErrores(zona, filas) {
    var veces = filas.reduce(function (t, f) { return t + f.veces; }, 0);
    if (!filas.length) { zona.appendChild(vacioGrande('Sin errores en este periodo.', null, 'listo')); return; }
    zona.appendChild(h('p', { class: 'resumen-periodo' },
      h('strong', { text: num(filas.length) }), filas.length === 1 ? ' error distinto · ' : ' errores distintos · ',
      h('strong', { text: num(veces) }), veces === 1 ? ' vez en total' : ' veces en total'));
    var lista = [];
    filas.forEach(function (f, i) {
      var idPila = 'pila-' + i;
      var pila = h('div', { class: 'pila', id: idPila, hidden: true }, h('pre', { text: f.pila || 'No llegó la pila de este error.', tabindex: '0', 'aria-label': 'Pila del error' }));
      var fila = h('button', { type: 'button', class: 'fila', 'aria-expanded': 'false', 'aria-controls': idPila, on: { click: function () {
        var abre = pila.hidden;
        pila.hidden = !abre; fila.setAttribute('aria-expanded', abre ? 'true' : 'false');
      } } },
        h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo error-mensaje', text: f.mensaje })),
        h('span', { class: 'celda' }, h('span', { class: 'rot', text: 'Versión: ' }), f.version, h('span', { class: 'fila-meta error-plataforma', text: f.plataforma })),
        celda(f.ruta, 'Ruta'),
        celda(num(f.veces), 'Veces', 'celda-num'),
        celda(num(f.cuentas), 'Cuentas afectadas', 'celda-num'),
        momento(f.primera, 'Primera vez'),
        momento(f.ultima, 'Última vez'),
        chevron());
      lista.push(fila, pila);
    });
    zona.appendChild(tabla('t-errores', ['Mensaje', 'Versión', 'Ruta', 'Veces', 'Cuentas', 'Primera vez', 'Última vez'], lista, true));
  }
  RENDER.errores = function (c, vivo) {
    return porPeriodo(c, vivo, { id: 'errores', funcion: 'admin_errores_app', periodos: [1, 7, 30], pintar: pintarErrores });
  };

  /* Todos los días del periodo, también los que no tuvieron visitas. */
  function serieDeDias(filas, n) {
    var fin = isoLocal(new Date()), por = {};
    filas.forEach(function (x) {
      if (x.dia > fin) { fin = x.dia; }
      var d = por[x.dia] || (por[x.dia] = {});
      d[x.sitio] = (d[x.sitio] || 0) + x.visitas;
    });
    var p = fin.split('-'), serie = [];
    for (var i = n - 1; i >= 0; i--) {
      var dia = isoLocal(new Date(+p[0], +p[1] - 1, +p[2] - i));
      serie.push({ dia: dia, portada: (por[dia] || {}).portada || 0, app: (por[dia] || {}).app || 0 });
    }
    return serie;
  }
  function diaDeSerie(dia) { return diaCorto(dia + 'T12:00:00'); }
  function graficaVisitas(serie) {
    var max = 0, total = 0, mejor = serie[0];
    serie.forEach(function (x) {
      var t = x.portada + x.app;
      total += t;
      if (t > max) { max = t; mejor = x; }
    });
    var barras = h('div', { class: 'visitas-barras', role: 'img', 'aria-label': 'Visitas por día: ' + num(total) + ' en ' + serie.length + ' días. El día con más fue el ' +
      diaDeSerie(mejor.dia) + ', con ' + num(max) + '. Los números de cada día están en la tabla de abajo.' });
    serie.forEach(function (x) {
      var col = h('span', { class: 'visitas-dia', title: diaDeSerie(x.dia) + ': portada ' + num(x.portada) + ', app ' + num(x.app) });
      SITIOS.forEach(function (s) {
        if (!x[s[0]]) { return; }
        var tramo = h('span', { class: 'visitas-tramo sitio-' + s[0] });
        tramo.style.height = (x[s[0]] / max * 100) + '%';
        col.appendChild(tramo);
      });
      barras.appendChild(col);
    });
    var cuerpo = h('tbody', null, serie.slice().reverse().map(function (x) {
      return h('tr', null, h('th', { scope: 'row', text: diaDeSerie(x.dia) }), h('td', { text: num(x.portada) }), h('td', { text: num(x.app) }));
    }));
    return h('div', { class: 'visitas-grafica' },
      h('ul', { class: 'leyenda' }, SITIOS.map(function (s) { return h('li', null, h('span', { class: 'muestra sitio-' + s[0], 'aria-hidden': 'true' }), s[1]); })),
      h('p', { class: 'visitas-max', text: 'Máximo en un día: ' + num(max) }),
      barras,
      h('div', { class: 'consumo-ejes', 'aria-hidden': 'true' }, h('span', { text: diaDeSerie(serie[0].dia) }), h('span', { text: diaDeSerie(serie[serie.length - 1].dia) })),
      h('details', { class: 'det visitas-tabla' }, h('summary', { text: 'Ver los números en una tabla' }),
        h('table', null, h('caption', { class: 'oculto-visual', text: 'Visitas por día y por sitio' }),
          h('thead', null, h('tr', null, h('th', { scope: 'col', text: 'Día' }), h('th', { scope: 'col', text: 'Portada' }), h('th', { scope: 'col', text: 'App' }))), cuerpo)));
  }
  function losPrimeros(filas) { return filas.slice().sort(function (a, b) { return b.visitas - a.visitas; }).slice(0, TOPE_FILAS); }
  function pintarVisitas(zona, d, dias) {
    if (!d.dias.length && !d.rutas.length && !d.origenes.length) { zona.appendChild(vacioGrande('Sin visitas en este periodo.', null, 'visitas')); return; }
    zona.appendChild(h('div', { class: 'visitas-totales' }, SITIOS.map(function (s) {
      var filas = d.dias.filter(function (x) { return x.sitio === s[0]; });
      var v = filas.reduce(function (t, x) { return t + x.visitas; }, 0), p = filas.reduce(function (t, x) { return t + x.personas; }, 0);
      return h('div', { class: 'cifra', 'data-sitio': s[0] }, h('p', { class: 'cifra-valor', text: num(v) }), h('p', { class: 'cifra-rotulo', text: 'Visitas a la ' + s[1].toLowerCase() }),
        h('p', { class: 'cifra-sub', text: num(p) + ' personas, sumadas día por día' }));
    })));
    zona.appendChild(h('div', { class: 'bloque' }, titulo('Visitas por día'), graficaVisitas(serieDeDias(d.dias, dias))));
    var rutas = losPrimeros(d.rutas).map(function (x) {
      return h('div', { class: 'fila' }, h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: x.ruta })),
        celda(PIEZAS[x.sitio] || bonito(x.sitio), 'Sitio'), celda(num(x.visitas), 'Visitas', 'celda-num'));
    });
    var origenes = losPrimeros(d.origenes).map(function (x) {
      return h('div', { class: 'fila' }, h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo', text: x.origen })), celda(num(x.visitas), 'Visitas', 'celda-num'));
    });
    zona.appendChild(h('div', { class: 'dos-columnas' },
      h('div', { class: 'bloque' }, titulo('Rutas con más visitas'), rutas.length ? tabla('t-rutas', ['Ruta', 'Sitio', 'Visitas'], rutas) : h('p', { class: 'vacio', text: 'No hay rutas anotadas.' })),
      h('div', { class: 'bloque' }, titulo('¿De dónde llegan?'), origenes.length ? tabla('t-origenes', ['Origen', 'Visitas'], origenes) : h('p', { class: 'vacio', text: 'No hay orígenes anotados.' }))));
  }
  RENDER.visitas = function (c, vivo) {
    return porPeriodo(c, vivo, { id: 'visitas', funcion: 'admin_visitas', periodos: [7, 30, 90], pintar: pintarVisitas,
      nota: 'Conteo propio, sin cookies; «personas» es aproximado.' });
  };

  /* ---------- Accesos ---------- */
  /* «Control: Resumen, Personas · Solo ver: Reportes · Sin acceso: Accesos» */
  function resumenPermisos(p) {
    var por = { 2: [], 1: [], 0: [] };
    CON_PERMISO.forEach(function (s) { por[(p && p[s.id]) | 0].push(NOMBRE_SECCION[s.id]); });
    if (por[2].length === CON_PERMISO.length) { return 'Control en todo'; }
    return [2, 1, 0].filter(function (n) { return por[n].length; }).map(function (n) { return (n === 2 ? 'Control' : (n === 1 ? 'Solo ver' : 'Sin acceso')) + ': ' + por[n].join(', '); }).join(' · ');
  }
  var AVISO_DUENO = 'Un dueño puede dar y quitar accesos y cambiarlo todo, incluso el dinero que se muestra. Dalo solo a quien de verdad lo necesite.';
  RENDER.accesos = function (c, vivo) {
    var editar = !!yo && yo.rol === 'dueno' && nivelDe('accesos') >= 2;
    function pintar() {
      return rpc('admin_accesos').then(function (d) {
        if (!vivo()) { return; }
        vaciar(c);
        var filas = (d.filas || []).map(function (f) {
          var yoMismo = !!miId && f.persona_id === miId;
          var quitar = null;
          if (editar && !yoMismo) {
            quitar = h('button', { type: 'button', class: 'btn btn-peligro btn-chico', 'aria-label': 'Quitar acceso a ' + (f.nombre || f.correo), on: { click: function () {
              confirmar('Quitar acceso', 'Se le quitará a ' + (f.nombre || f.correo) + ' la entrada al back office. Queda anotado en la bitácora.', 'Quitar acceso', true, quitar).then(function (si) {
                if (!si) { return; }
                rpc('admin_acceso_quitar', { p_persona: f.persona_id }).then(function () { aviso('Listo. Acceso quitado.'); pintar(); })
                  .catch(function (e) { errorEn(null, e); });
              });
            } } }, icono('quitar', 16), 'Quitar acceso');
          }
          return h('div', { class: 'fila' },
            h('span', { class: 'celda-principal' }, h('span', { class: 'fila-titulo' }, f.nombre || 'Sin nombre', yoMismo ? h('span', { class: 'tu', text: ' · Tú' }) : null),
              h('span', { class: 'fila-meta', text: f.correo })),
            celda(nombreRol(f.rol), 'Rol'),
            h('span', { class: 'celda permisos celda-ancha', text: resumenPermisos(f.permisos) }),
            celda(fecha(f.desde), 'Desde'),
            editar ? h('span', { class: 'celda celda-fin' }, quitar) : h('span'));
        });
        c.appendChild(h('div', { class: 'bloque' }, titulo('¿Quién tiene acceso hoy?'),
          filas.length ? tabla('t-accesos', ['Persona', 'Rol', '¿Qué puede hacer?', 'Desde', ''], filas) : h('p', { class: 'vacio', text: 'Todavía no hay accesos.' })));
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
    var alertaDueno = h('p', { class: 'alerta-campo', hidden: true }, icono('alerta', 14), AVISO_DUENO);
    var matriz = h('div', { class: 'matriz' });
    var selects = {};
    CON_PERMISO.forEach(function (s) {
      var sel = h('select', { id: 'nivel-' + s.id, 'aria-label': NOMBRE_SECCION[s.id] }, (s.id === 'accesos' ? [0, 1] : [0, 1, 2]).map(function (n) { return h('option', { value: n, text: NIVELES[n] }); }));
      selects[s.id] = sel;
      matriz.appendChild(h('label', { for: 'nivel-' + s.id, text: s.titulo })); matriz.appendChild(sel);
    });
    function actualizar() {
      var r = ROLES[rol.value];
      mostrarEl(matriz, rol.value === 'a_medida');
      mostrarEl(alertaDueno, rol.value === 'dueno');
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
      if (rol.value === 'a_medida') { var p = {}; CON_PERMISO.forEach(function (s) { p[s.id] = +selects[s.id].value; }); args.p_permisos = p; }
      confirmar('Dar acceso', 'Se le dará a ' + c + ' el rol «' + ROLES[rol.value].n + '». Ya debe tener cuenta en MiSan. ' + (rol.value === 'dueno' ? AVISO_DUENO + ' ' : '') + 'Queda anotado en la bitácora.', 'Dar acceso', rol.value === 'dueno', b).then(function (si) {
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
      h('label', { class: 'campo' }, h('span', { text: 'Rol' }), rol), ayuda, alertaDueno, matriz, err, b);
    actualizar();
    return h('div', { class: 'ficha alta' }, h('h3', { text: 'Dar acceso a alguien' }), f);
  }

  /* ---------- Arranque ---------- */
  function arrancar() {
    document.querySelector('.marca-logo').appendChild(logoMarca());
    agregar(vaciar(document.querySelector('.marca-nombre')), logoPalabra());
    $('salir').insertBefore(icono('salir', 20), $('salir').firstChild);
    $('salir').setAttribute('title', 'Cerrar la sesión'); $('salir').setAttribute('aria-label', 'Cerrar sesión');
    enlazarEntrada();
    ['pointerdown', 'keydown', 'touchstart', 'scroll'].forEach(function (ev) {
      document.addEventListener(ev, function () { if (yo) { tocar(); } }, { passive: true, capture: true });
    });
    document.addEventListener('click', function (ev) {
      if ($('menu').classList.contains('mas-abierto') && !(ev.target.closest && ev.target.closest('.menu-mas, .menu-hoja'))) { cerrarMas(); }
    });
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState !== 'visible' || !yo) { return; }
      if (marcaVencida()) { cerrarSesion(MSG_INACTIVO); return; }
      /* Al volver a la pestaña, Resumen y Avisos se ponen al día si pasaron más de 5 minutos */
      if (rutaActual && (rutaActual.sec === 'resumen' || rutaActual.sec === 'avisos') && Date.now() - cargadoEn > REFRESCO_MS) { mostrar(rutaActual.sec, rutaActual.sub); }
      contarReportesAbiertos();
    });
    window.addEventListener('popstate', alCambiarDireccion);
    window.addEventListener('hashchange', alCambiarDireccion);
    return fetch('./config.json', { cache: 'no-store' }).then(function (r) { if (!r.ok) { throw new Error('config'); } return r.json(); }).then(function (j) {
      cfg = j;
      pintarEntorno(false);
      try {
        Object.keys(window.localStorage).filter(function (k) { return k.indexOf('sb-') === 0; }).forEach(function (k) { window.localStorage.removeItem(k); });
      } catch (e) { /* restos de la versión anterior: si no se puede, no pasa nada */ }
      /* x-misan-app va en todas las peticiones (datos y entrada): sin ella, la API rechaza a quien está en un san en dólares. */
      sb = window.supabase.createClient(location.origin, cfg.anon, { auth: { storage: window.sessionStorage, persistSession: true, autoRefreshToken: true, detectSessionInUrl: false },
        global: { headers: { 'x-misan-app': 'panel' } } });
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
