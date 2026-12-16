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
    return d.toLocaleString('es-DO', o);
  }
  function fechaDia(s) {
    if (!s) { return '—'; }
    var p = String(s).slice(0, 10).split('-');
    if (p.length !== 3) { return String(s); }
    return new Date(+p[0], +p[1] - 1, +p[2]).toLocaleDateString('es-DO', { day: 'numeric', month: 'short', year: 'numeric' });
  }
  function num(n) { return (n === null || n === undefined) ? '—' : Number(n).toLocaleString('es-DO'); }
  function dinero(n) { return (n === null || n === undefined) ? '—' : 'RD$ ' + Number(n).toLocaleString('es-DO'); }
  function bonito(t) { t = String(t == null ? '' : t).replace(/_/g, ' '); return t.charAt(0).toUpperCase() + t.slice(1); }
  function etiqueta(texto, tono) { return h('span', { class: 'etiqueta et-' + (tono || 'ok'), text: texto }); }
  function nivelDe(s) { return (yo && yo.permisos && yo.permisos[s]) | 0; }
  function mostrarEl(e, v) { e.hidden = !v; }

  function tonoEstadoSan(e) {
    e = String(e || '');
    if (/activ|curso/i.test(e)) { return 'ok'; }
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
  function irA(id) {
    mostrarEl($('cargando'), false);
    VISTAS.forEach(function (v) { mostrarEl($(v), v === id); });
    var app = id === 'v-app';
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
    $('quien').textContent = (yo.nombre || '') + ' · ' + ((ROLES[yo.rol] && ROLES[yo.rol].n) || bonito(yo.rol));
    irA('v-app');
    construirMenu(true);
  }
  function construirMenu(navegar) {
    var visibles = SECCIONES.filter(function (s) { return nivelDe(s.id) >= 1; });
    var menu = vaciar($('menu'));
    visibles.forEach(function (s) {
      menu.appendChild(h('button', { type: 'button', 'data-sec': s.id, text: s.titulo, on: { click: function () { mostrar(s.id); } } }));
    });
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
  var RENDER = {};
  function mostrar(id) {
    if (nivelDe(id) < 1) { return; }
    gen++;
    var mi = gen;
    if (location.hash !== '#' + id) { history.replaceState(null, '', '#' + id); }
    marcarMenu(id);
    var panel = vaciar($('panel'));
    var tit = SECCIONES.filter(function (s) { return s.id === id; })[0].titulo;
    panel.appendChild(h('h2', { text: tit }));
    var cuerpo = h('div', { class: 'cuerpo' }, h('p', { class: 'cargando', text: 'Cargando…' }));
    panel.appendChild(cuerpo);
    panel.focus({ preventScroll: true });
    Promise.resolve().then(function () { return RENDER[id](cuerpo, function () { return mi === gen; }); })
      .catch(function (e) { if (mi === gen) { vaciar(cuerpo); errorEn(cuerpo, e); } });
  }

  /* ---------- Resumen ---------- */
  RENDER.resumen = function (c, vivo) {
    return rpc('admin_resumen').then(function (d) {
      if (!vivo()) { return; }
      vaciar(c);
      var p = d.pagos || {}, a = d.avisos || {}, s = d.salud || {};
      var tono = { bien: 'ok', aviso: 'oro', falla: 'rojo' }[s.estado] || 'neutro';
      var textoS = { bien: 'Bien', aviso: 'Con aviso', falla: 'Con falla' }[s.estado] || 'Sin datos';
      c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Servidor' }),
        h('div', { class: 'salud' }, etiqueta(textoS, tono),
          h('span', { class: 'salud-texto', text: s.cuando ? 'Revisado ' + fecha(s.cuando, true) : 'Todavía no hay revisiones.' }))));
      function cifra(rotulo, valor, alerta) { return h('div', { class: 'cifra' + (alerta ? ' cifra-alerta' : '') }, h('dt', { text: rotulo }), h('dd', { text: num(valor) })); }
      c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'De un vistazo' }),
        h('dl', { class: 'cifras' },
          cifra('Personas', d.personas && d.personas.total),
          cifra('Nuevas en 7 días', d.personas && d.personas.nuevas_7d),
          cifra('Reportes abiertos', d.reportes && d.reportes.abiertos, (d.reportes && d.reportes.abiertos) > 0),
          cifra('Pagos por revisar', p.esperando_revision, p.esperando_revision > 0),
          cifra('Pagos confirmados, 7 días', p.confirmados_7d),
          cifra('Pagos confirmados, 30 días', p.confirmados_30d),
          cifra('Avisos en cola', a.pendientes),
          cifra('Avisos enviados, 24 h', a.enviados_24h),
          cifra('Avisos fallidos, 24 h', a.fallidos_24h, a.fallidos_24h > 0))));
      var estados = Object.keys(d.sanes || {});
      var ls = h('div', { class: 'lista' });
      estados.forEach(function (k) {
        ls.appendChild(h('div', { class: 'fila' }, h('div', { class: 'fila-linea' }, etiqueta(bonito(k), tonoEstadoSan(k))),
          h('div', { class: 'fila-meta tabular', text: num(d.sanes[k]) + (d.sanes[k] === 1 ? ' san' : ' sanes') })));
      });
      c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Sanes por estado' }), estados.length ? ls : h('p', { class: 'vacio', text: 'Todavía no hay sanes.' })));
      var lv = h('div', { class: 'lista' });
      (d.versiones || []).forEach(function (v) {
        lv.appendChild(h('div', { class: 'fila' },
          h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: PIEZAS[v.pieza] || bonito(v.pieza) }), h('span', { class: 'tabular', text: v.version })),
          h('div', { class: 'fila-meta tabular', text: String(v.sha || '').slice(0, 7) + ' · ' + fecha(v.cuando, true) })));
      });
      c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Lo que está en línea' }),
        (d.versiones || []).length ? lv : h('p', { class: 'vacio', text: 'Todavía no hay publicaciones anotadas.' })));
    });
  };

  /* ---------- Listas con «Ver más» ---------- */
  function listaPaginada(destino, o) {
    vaciar(destino);
    var lista = h('div', { class: 'lista' });
    var pie = h('div', { class: 'pie-lista' });
    destino.appendChild(lista); destino.appendChild(pie);
    var desde = 0, total = 0, cargando = false;
    function cargar() {
      if (cargando) { return Promise.resolve(); }
      cargando = true;
      return o.pedir(desde).then(function (d) {
        total = d.total || 0;
        (d.filas || []).forEach(function (f) { lista.appendChild(o.fila(f)); });
        desde += (d.filas || []).length;
        vaciar(pie);
        if (!desde) { pie.appendChild(h('span', { class: 'vacio', text: o.vacio })); }
        else {
          pie.appendChild(h('span', { class: 'tabular', text: 'Mostrando ' + num(desde) + ' de ' + num(total) }));
          if (desde < total) { pie.appendChild(h('button', { type: 'button', class: 'btn btn-secundario btn-chico', text: 'Ver más', on: { click: function () { cargar(); } } })); }
        }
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
    var tab = 'personas', busq = { personas: '', sanes: '' }, estadoSan = '', estadosConocidos = [];
    var puedeResumen = nivelDe('resumen') >= 1;
    var pre = puedeResumen ? rpc('admin_resumen').then(function (d) { estadosConocidos = Object.keys((d && d.sanes) || {}); }, function () {}) : Promise.resolve();
    function pintar() {
      if (!vivo()) { return; }
      vaciar(c);
      c.appendChild(pestanas([['personas', 'Personas'], ['sanes', 'Sanes']], tab, function (t) { tab = t; pintar(); }));
      var inp = h('input', { type: 'search', 'aria-label': tab === 'personas' ? 'Buscar persona' : 'Buscar san', placeholder: tab === 'personas' ? 'Nombre o correo' : 'Nombre del san', value: busq[tab], autocomplete: 'off' });
      var sel = null;
      if (tab === 'sanes' && estadosConocidos.length) {
        sel = h('select', { 'aria-label': 'Estado del san' }, h('option', { value: '', text: 'Todos los estados' }),
          estadosConocidos.map(function (e) { return h('option', { value: e, text: bonito(e) }); }));
        sel.value = estadoSan;
      }
      var zona = h('div');
      var form = h('form', { class: 'buscar', role: 'search', on: { submit: function (ev) { ev.preventDefault(); busq[tab] = inp.value.trim(); if (sel) { estadoSan = sel.value; } lista(); } } },
        inp, sel, h('button', { class: 'btn btn-secundario', type: 'submit', text: 'Buscar' }));
      c.appendChild(form); c.appendChild(zona);
      function lista() {
        if (tab === 'personas') {
          return listaPaginada(zona, {
            vacio: 'No encontramos personas con esa búsqueda.',
            pedir: function (d) { return rpc('admin_personas', { p_buscar: busq.personas, p_limite: 30, p_desde: d }); },
            fila: function (f) {
              return h('button', { type: 'button', class: 'fila', on: { click: function () { fichaPersona(c, f.id, pintar, vivo); } } },
                h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), f.de_prueba ? etiqueta('Prueba', 'neutro') : null),
                h('div', { class: 'fila-meta', text: [f.correo, plural(f.sanes, 'san', 'sanes'), 'organiza ' + num(f.organiza), 'desde ' + fecha(f.desde)].join(' · ') }));
            }
          });
        }
        return listaPaginada(zona, {
          vacio: 'No encontramos sanes con esa búsqueda.',
          pedir: function (d) { var a = { p_buscar: busq.sanes, p_limite: 30, p_desde: d }; if (estadoSan) { a.p_estado = estadoSan; } return rpc('admin_sanes', a); },
          fila: function (f) {
            return h('button', { type: 'button', class: 'fila', on: { click: function () { fichaSan(c, f.id, pintar, vivo); } } },
              h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), etiqueta(bonito(f.estado), tonoEstadoSan(f.estado)), f.plus ? etiqueta('Plus', 'oro') : null),
              h('div', { class: 'fila-meta', text: ['Organiza ' + (f.organiza || '—'), plural(f.miembros, 'miembro', 'miembros'), dinero(f.cuota), f.proxima_fecha ? 'próxima ' + fechaDia(f.proxima_fecha) : 'sin próxima fecha'].join(' · ') }));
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
    c.appendChild(h('button', { type: 'button', class: 'btn btn-texto volver', text: '← ' + volverTexto, on: { click: volver } }));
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
      cuerpo.appendChild(h('div', { class: 'ficha-cab' }, h('h2', { text: p.nombre || 'Sin nombre' })));
      cuerpo.appendChild(datos([
        ['Correo', p.correo || '—'], ['Teléfono', p.telefono || '—'], ['En MiSan desde', fecha(p.desde)],
        ['Acceso al back office', p.acceso ? ((ROLES[p.acceso.rol] && ROLES[p.acceso.rol].n) || bonito(p.acceso.rol)) : 'Ninguno']
      ]));
      cuerpo.appendChild(h('p', { class: 'sub', text: 'Ver esta ficha queda anotado en la bitácora.' }));
      var ls = h('div', { class: 'lista' });
      (p.sanes || []).forEach(function (s) {
        ls.appendChild(h('button', { type: 'button', class: 'fila', on: { click: function () { fichaSan(c, s.id, function () { fichaPersona(c, id, volver, vivo, volverTexto); }, vivo, 'Volver a ' + (p.nombre || 'la persona')); } } },
          h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: s.nombre }), etiqueta(bonito(s.estado), tonoEstadoSan(s.estado))),
          h('div', { class: 'fila-meta', text: s.papel === 'organiza' ? 'Lo organiza' : 'Participa' })));
      });
      cuerpo.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Sanes' }), (p.sanes || []).length ? ls : h('p', { class: 'vacio', text: 'No está en ningún san.' })));
    }).catch(function (e) { vaciar(cuerpo); errorEn(cuerpo, e); });
  }

  function fichaSan(c, id, volver, vivo, volverTexto) {
    var cuerpo = fichaBase(c, volverTexto || 'Volver a la lista', volver);
    function cargar() {
      return rpc('admin_san', { p_id: id }).then(function (s) {
        if (!vivo()) { return; }
        vaciar(cuerpo);
        var plus = s.plus || {};
        cuerpo.appendChild(h('div', { class: 'ficha-cab' }, h('h2', { text: s.nombre || 'Sin nombre' }), etiqueta(bonito(s.estado), tonoEstadoSan(s.estado)), plus.activo ? etiqueta('Plus', 'oro') : null));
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
          cuerpo.appendChild(h('div', { class: 'acciones' }, botones));
        }
        var lm = h('div', { class: 'lista' });
        (s.miembros || []).forEach(function (m) {
          lm.appendChild(h('div', { class: 'fila' }, h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: m.nombre || 'Sin nombre' })), h('div', { class: 'fila-meta', text: plural(m.numeros, 'número', 'números') })));
        });
        cuerpo.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Miembros' }), (s.miembros || []).length ? lm : h('p', { class: 'vacio', text: 'Todavía no tiene miembros.' })));
        var lf = h('div', { class: 'lista' });
        (s.fechas || []).forEach(function (f) {
          var pg = f.pagos || {};
          lf.appendChild(h('div', { class: 'fila' },
            h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: 'Fecha ' + f.n + ' · ' + fechaDia(f.fecha) }), etiqueta(f.entregada ? 'Entregada' : 'Pendiente', f.entregada ? 'ok' : 'neutro')),
            h('div', { class: 'fila-meta', text: num(pg.confirmados) + ' confirmados · ' + num(pg.esperando) + ' por revisar · ' + num(pg.pendientes) + ' sin pagar' })));
        });
        cuerpo.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Fechas de entrega' }), (s.fechas || []).length ? lf : h('p', { class: 'vacio', text: 'Todavía no tiene fechas.' })));
      }).catch(function (e) { vaciar(cuerpo); errorEn(cuerpo, e); });
    }
    function cambiarPlus(args, ok) {
      rpc('admin_san_plus', args).then(function () { aviso(ok); return cargar(); }).catch(function (e) { errorEn(null, e); });
    }
    cargar();
  }

  /* ---------- Avisos ---------- */
  var PLANTILLAS = { recordatorio_pago: 'Recordatorio de pago', te_toca_cobrar: 'Te toca cobrar', pago_confirmado: 'Pago confirmado', pago_avisado: 'Pago avisado', pago_avisado_org: 'Pago avisado (a quien organiza)' };
  var ESTADO_PLANTILLA = { approved: ['Aprobada', 'verde'], pending: ['En revisión', 'oro'], rejected: ['Rechazada', 'rojo'], paused: ['Pausada por Meta', 'rojo'], disabled: ['Desactivada', 'rojo'] };

  function bloqueWhatsapp(wa, editar, recargar) {
    var estado = wa.numero_publico === null || wa.numero_publico === undefined ? ['Falta el número de MiSan', 'neutro'] : (wa.pausado ? ['En pausa', 'oro'] : ['Encendido', 'verde']);
    var hoy = wa.hoy || {};
    var caja = h('div', { class: 'bloque wa' }, h('h3', { text: 'WhatsApp' }),
      h('div', { class: 'salud' }, etiqueta(estado[0], estado[1]),
        h('span', { class: 'salud-texto tabular', text: 'Hoy: ' + num(hoy.enviados) + (hoy.enviados === 1 ? ' enviado · ' : ' enviados · ') + num(hoy.pendientes) + ' en cola · ' + num(hoy.omitidos) + (hoy.omitidos === 1 ? ' omitido · ' : ' omitidos · ') + num(hoy.fallidos) + (hoy.fallidos === 1 ? ' fallido' : ' fallidos') })),
      h('p', { class: 'sub', text: wa.vinculados === 1 ? '1 persona tiene WhatsApp conectado.' : num(wa.vinculados) + ' personas tienen WhatsApp conectado.' }));
    var lp = h('div', { class: 'lista' });
    (wa.plantillas || []).forEach(function (p) {
      var e = p.estado === null || p.estado === undefined ? ['Sin registrar en Meta', 'neutro'] : (ESTADO_PLANTILLA[p.estado] || [String(p.estado), 'neutro']);
      lp.appendChild(h('div', { class: 'fila' }, h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: PLANTILLAS[p.nombre] || bonito(p.nombre) })),
        h('div', { class: 'fila-meta' }, etiqueta(e[0], e[1]))));
    });
    caja.appendChild(h('h3', { class: 'wa-sub', text: 'Plantillas en Meta' }));
    caja.appendChild(lp);
    if (!editar) {
      caja.appendChild(h('h3', { class: 'wa-sub', text: 'Límites' }));
      caja.appendChild(datos([
        ['Tope de mensajes al día', num(wa.tope_diario)], ['Tope por persona al día', num(wa.tope_destino)],
        ['Número de WhatsApp de MiSan', wa.numero_publico || 'Sin número'], ['Gratis para todos hasta', wa.gratis_hasta ? fechaDia(wa.gratis_hasta) : 'Sin fecha']]));
      return caja;
    }
    var zonaPausa = h('div', { class: 'acciones' });
    function botonPausa() {
      vaciar(zonaPausa);
      if (wa.pausado) {
        zonaPausa.appendChild(h('button', { type: 'button', class: 'btn btn-principal', text: 'Reanudar los envíos', on: { click: function () { guardar('wa_pausado', 'no', null); } } }));
      } else {
        zonaPausa.appendChild(h('button', { type: 'button', class: 'btn btn-peligro', text: 'Pausar los envíos', on: { click: pedirConfirmacion } }));
      }
    }
    function pedirConfirmacion() {
      vaciar(zonaPausa);
      zonaPausa.appendChild(h('div', { class: 'wa-confirma', role: 'alertdialog', 'aria-label': 'Confirmar pausa' },
        h('p', { text: 'Mientras esté en pausa no sale ningún WhatsApp. Lo que lleve más de 18 horas en cola ya no se envía.' }),
        h('div', { class: 'dlg-botones' },
          h('button', { type: 'button', class: 'btn btn-secundario', text: 'No', on: { click: botonPausa } }),
          h('button', { type: 'button', class: 'btn btn-peligro', text: 'Sí, pausar', on: { click: function () { guardar('wa_pausado', 'si', null); } } }))));
    }
    function guardar(clave, valor, errorEl) {
      if (errorEl) { errorEl.hidden = true; }
      return rpc('admin_avisos_guardar', { p_clave: clave, p_valor: valor }).then(function () { recargar('Guardado.'); })
        .catch(function (e) {
          if (e.codigo === 'dato_invalido' && errorEl) { errorEl.textContent = MENSAJES.dato_invalido; errorEl.hidden = false; }
          else { errorEn(errorEl ? null : caja, e); }
        });
    }
    botonPausa();
    caja.appendChild(h('h3', { class: 'wa-sub', text: 'Envíos' }));
    caja.appendChild(zonaPausa);
    caja.appendChild(h('h3', { class: 'wa-sub', text: 'Límites' }));
    var CAMPOS = [
      { clave: 'wa_tope_diario', rotulo: 'Tope de mensajes al día', atr: { type: 'number', inputmode: 'numeric', min: 1, max: 2000 }, valor: wa.tope_diario,
        ayuda: 'Entre 1 y 2000.', msg: 'Escribe un número entre 1 y 2000.', ok: function (v) { return /^\d+$/.test(v) && +v >= 1 && +v <= 2000; } },
      { clave: 'wa_tope_destino', rotulo: 'Tope por persona al día', atr: { type: 'number', inputmode: 'numeric', min: 1, max: 100 }, valor: wa.tope_destino,
        ayuda: 'Entre 1 y 100. Quien cobra recibe un aviso por cada pago: en un san de 27 personas, hasta 26 en un día.', msg: 'Escribe un número entre 1 y 100.', ok: function (v) { return /^\d+$/.test(v) && +v >= 1 && +v <= 100; } },
      { clave: 'wa_numero_publico', rotulo: 'Número de WhatsApp de MiSan', atr: { type: 'text', inputmode: 'numeric', autocomplete: 'off' }, valor: wa.numero_publico,
        ayuda: 'Solo números, con el código del país.', msg: 'Solo números, con el código del país. Ejemplo: 18095550100.', ok: function (v) { return v === '' || /^[1-9]\d{7,14}$/.test(v); } },
      { clave: 'wa_gratis_hasta', rotulo: 'Gratis para todos hasta', atr: { type: 'date' }, valor: wa.gratis_hasta,
        ayuda: null, msg: 'Elige una fecha.', ok: function (v) { return /^\d{4}-\d{2}-\d{2}$/.test(v); } }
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
        h('div', { class: 'campo' }, h('label', { for: id, text: c.rotulo }), c.inp),
        c.ayuda ? h('p', { class: 'ayuda', id: id + '-ayuda', text: c.ayuda }) : null, c.err));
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
      rpc('admin_avisos_guardar_varios', { p_cambios: cambios }).then(function () { recargar('Límites guardados.'); })
        .catch(function (e) {
          guardando = false; enviar.textContent = 'Guardar cambios'; revisar();
          errorEn(form, e);
          errorGeneral = form.firstChild && form.firstChild.classList && form.firstChild.classList.contains('error') ? form.firstChild : null;
        });
    });
    caja.appendChild(form);
    return caja;
  }

  RENDER.avisos = function (c, vivo) {
    return cargarAvisos(c, vivo, '');
  };
  function cargarAvisos(c, vivo, mensaje) {
    return rpc('admin_avisos').then(function (d) {
      if (!vivo()) { return; }
      vaciar(c);
      var lc = h('div', { class: 'lista' });
      (d.por_canal || []).forEach(function (k) {
        lc.appendChild(h('div', { class: 'fila' },
          h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: bonito(k.canal) }), k.fallidos_24h > 0 ? etiqueta('Con fallos', 'rojo') : etiqueta('Sin fallos', 'ok')),
          h('div', { class: 'fila-meta tabular', text: num(k.pendientes) + ' en cola · ' + num(k.enviados_24h) + ' enviados · ' + num(k.fallidos_24h) + ' fallidos (24 h)' })));
      });
      c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Por canal' }), (d.por_canal || []).length ? lc : h('p', { class: 'vacio', text: 'Todavía no hay avisos.' })));
      var lf = h('div', { class: 'lista' });
      (d.ultimos_fallos || []).forEach(function (f) {
        lf.appendChild(h('div', { class: 'fila' },
          h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: bonito(f.canal) + ' · ' + (f.plantilla || 'sin plantilla') }), etiqueta('Falló', 'rojo')),
          h('div', { class: 'fila-meta', text: fecha(f.creado, true) + ' · ' + (f.error || 'sin detalle') })));
      });
      c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Últimos fallos' }), (d.ultimos_fallos || []).length ? lf : h('p', { class: 'vacio', text: 'No hay fallos recientes.' })));
      var wa = d.ajustes && d.ajustes.whatsapp;
      if (wa) {
        var caja = bloqueWhatsapp(wa, nivelDe('avisos') >= 2, function (m) { cargarAvisos(c, vivo, m); });
        if (mensaje) { caja.insertBefore(h('p', { class: 'nota', role: 'status', text: mensaje }), caja.children[1]); }
        c.appendChild(caja);
      } else {
        c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Ajustes' }), h('p', { class: 'vacio', text: 'Todavía no hay ajustes que cambiar aquí.' })));
      }
    });
  }

  /* ---------- Reportes ---------- */
  RENDER.reportes = function (c, vivo) {
    var estado = 'abierto';
    function pintar() {
      if (!vivo()) { return; }
      vaciar(c);
      var sel = h('select', { 'aria-label': 'Estado de los reportes' }, ESTADOS_REPORTE.map(function (e) { return h('option', { value: e[0], text: e[1] }); }));
      sel.value = estado;
      c.appendChild(h('div', { class: 'buscar' }, sel));
      sel.addEventListener('change', function () { estado = sel.value; pintar(); });
      var zona = h('div'); c.appendChild(zona);
      var editar = nivelDe('reportes') >= 2;
      listaPaginada(zona, {
        vacio: 'No hay reportes en este estado.',
        pedir: function (d) { return rpc('admin_reportes', { p_estado: estado, p_limite: 50, p_desde: d }); },
        fila: function (r) { return filaReporte(r, editar, pintar); }
      });
    }
    pintar();
  };
  function filaReporte(r, editar, recargar) {
    var nombreEstado = (ESTADOS_REPORTE.filter(function (e) { return e[0] === r.estado; })[0] || [0, bonito(r.estado)])[1];
    var art = h('article', { class: 'reporte' },
      h('div', { class: 'reporte-cab' }, etiqueta(nombreEstado, r.estado === 'abierto' ? 'rojo' : (r.estado === 'resuelto' ? 'ok' : 'neutro')),
        h('strong', { text: (r.persona && r.persona.nombre) || 'Sin nombre' }), r.de_prueba ? etiqueta('Prueba', 'neutro') : null,
        h('span', { class: 'fila-meta', text: fecha(r.creado, true) })),
      h('p', { class: 'reporte-texto', text: r.texto || '' }),
      h('div', { class: 'fila-meta', text: 'Pantalla: ' + (r.pantalla || '—') + ' · Versión: ' + (r.version || '—') }));
    if (r.nota_interna && !editar) { art.appendChild(h('p', { class: 'nota-interna', text: 'Nota interna: ' + r.nota_interna })); }
    if (editar) {
      var sel = h('select', { 'aria-label': 'Nuevo estado' }, ESTADOS_REPORTE.map(function (e) { return h('option', { value: e[0], text: e[1] }); }));
      sel.value = r.estado;
      var nota = h('textarea', { 'aria-label': 'Nota interna', maxlength: 2000 }); nota.value = r.nota_interna || '';
      var b = h('button', { type: 'submit', class: 'btn btn-secundario btn-chico', text: 'Guardar' });
      var f = h('form', { on: { submit: function (ev) {
        ev.preventDefault(); b.disabled = true;
        rpc('admin_reporte_marcar', { p_id: r.id, p_estado: sel.value, p_nota: nota.value.trim() || null })
          .then(function () { aviso('Listo. Reporte actualizado.'); recargar(); })
          .catch(function (e) { errorEn(null, e); b.disabled = false; });
      } } }, h('label', { class: 'campo' }, h('span', { text: 'Estado' }), sel), h('label', { class: 'campo' }, h('span', { text: 'Nota interna (solo la ve el equipo)' }), nota), b);
      art.appendChild(f);
    }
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
          vacio: 'Todavía no hay movimientos.',
          pedir: function (d) { return rpc('admin_bitacora', { p_limite: 100, p_desde: d }); },
          fila: function (f) {
            var tieneDatos = f.datos && typeof f.datos === 'object' && Object.keys(f.datos).length;
            return h('div', { class: 'fila' },
              h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: (f.quien_nombre || 'Alguien') + ': ' + (ACCIONES[f.accion] || bonito(f.accion)) }), f.seccion ? etiqueta(NOMBRE_SECCION[f.seccion] || bonito(f.seccion), 'neutro') : null),
              h('div', { class: 'fila-meta' }, fecha(f.cuando, true) + (f.objetivo ? ' · ' + f.objetivo : ''),
                tieneDatos ? h('details', { class: 'det' }, h('summary', { text: 'Ver detalle' }), h('pre', { text: JSON.stringify(f.datos, null, 2) })) : null));
          }
        });
        return;
      }
      zona.appendChild(h('p', { class: 'cargando', text: 'Cargando…' }));
      rpc('admin_versiones').then(function (d) {
        if (!vivo()) { return; }
        vaciar(zona);
        var lp = h('div', { class: 'lista' });
        (d.publicaciones || []).forEach(function (p) {
          lp.appendChild(h('div', { class: 'fila' }, h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: PIEZAS[p.pieza] || bonito(p.pieza) }), h('span', { class: 'tabular', text: p.version })),
            h('div', { class: 'fila-meta tabular', text: String(p.sha || '').slice(0, 7) + ' · ' + fecha(p.cuando, true) })));
        });
        zona.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Publicaciones' }), (d.publicaciones || []).length ? lp : h('p', { class: 'vacio', text: 'Todavía no hay publicaciones anotadas.' })));
        var lm = h('div', { class: 'lista' });
        (d.migraciones || []).forEach(function (m) {
          lm.appendChild(h('div', { class: 'fila' }, h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: m.nombre || '—' })), h('div', { class: 'fila-meta tabular', text: m.version })));
        });
        zona.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Cambios a la base de datos' }), (d.migraciones || []).length ? lm : h('p', { class: 'vacio', text: 'No hay cambios anotados.' })));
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
        var ls = h('div', { class: 'lista' });
        (d.filas || []).forEach(function (f) {
          ls.appendChild(h('div', { class: 'fila fila-col' },
            h('div', { class: 'fila-linea' }, h('span', { class: 'fila-titulo', text: f.nombre || 'Sin nombre' }), etiqueta((ROLES[f.rol] && ROLES[f.rol].n) || bonito(f.rol), f.rol === 'dueno' ? 'oro' : 'ok')),
            h('div', { class: 'fila-meta' }, f.correo + ' · desde ' + fecha(f.desde)),
            h('div', { class: 'fila-meta', text: resumenPermisos(f.permisos) }),
            editar ? h('div', null, h('button', { type: 'button', class: 'btn btn-peligro btn-chico', text: 'Quitar acceso', on: { click: function () {
              confirmar('Quitar acceso', 'Se le quitará a ' + (f.nombre || f.correo) + ' la entrada al back office. Queda anotado en la bitácora.', 'Quitar acceso', true).then(function (si) {
                if (!si) { return; }
                rpc('admin_acceso_quitar', { p_persona: f.persona_id }).then(function () { aviso('Listo. Acceso quitado.'); pintar(); })
                  .catch(function (e) { errorEn(null, e); });
              });
            } } })) : null));
        });
        c.appendChild(h('div', { class: 'bloque' }, h('h3', { text: 'Quién tiene acceso hoy' }), (d.filas || []).length ? ls : h('p', { class: 'vacio', text: 'Todavía no hay accesos.' })));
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
    return h('div', { class: 'bloque alta' }, h('h3', { text: 'Dar acceso a alguien' }), f);
  }

  /* ---------- Arranque ---------- */
  function arrancar() {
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
      var e = $('entorno');
      var real = cfg.entorno !== 'pruebas';
      e.textContent = real ? 'REAL' : 'QA';
      e.className = 'entorno ' + (real ? 'entorno-real' : 'entorno-qa');
      mostrarEl(e, true);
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
