/* SafeNav - roda em TODA pagina e em todo iframe, antes do script do site.
   O host troca o bloco SN_CFG pela configuracao real. */
(function () {
  'use strict';
  if (window.__snProtecao) return;
  try { Object.defineProperty(window, '__snProtecao', { value: true }); } catch (e) { return; }

  var CFG = /*SN_CFG*/{ "webrtc": true, "cor": "#E5352B" }/*FIM_CFG*/;
  var COR = CFG.cor || '#E5352B';
  var FUNDO = '#090D12';
  var CLARO = '#F4F2EE';
  var noop = function () {};

  /* ---------- Notificacoes: sempre negadas (push de anuncio) ---------- */
  try {
    if (window.Notification) {
      Object.defineProperty(Notification, 'permission', { get: function () { return 'denied'; } });
      Notification.requestPermission = function (cb) {
        if (typeof cb === 'function') cb('denied');
        return Promise.resolve('denied');
      };
    }
  } catch (e) {}

  /* ---------- Service worker: bloqueado (push e cache em disco) ---------- */
  try {
    if (navigator.serviceWorker && navigator.serviceWorker.register) {
      navigator.serviceWorker.register = function () {
        return Promise.reject(new DOMException('SafeNav: service worker bloqueado', 'SecurityError'));
      };
    }
  } catch (e) {}

  /* ---------- WebRTC: desligado (vaza IP real mesmo com VPN) ---------- */
  if (CFG.webrtc) {
    ['RTCPeerConnection', 'webkitRTCPeerConnection', 'RTCDataChannel', 'RTCSessionDescription', 'RTCIceCandidate']
      .forEach(function (n) {
        try { Object.defineProperty(window, n, { value: undefined, writable: false, configurable: false }); } catch (e) {}
      });
  }

  /* ---------- Picture-in-picture: desligado (uma tela so) ---------- */
  try {
    HTMLVideoElement.prototype.requestPictureInPicture = function () {
      return Promise.reject(new DOMException('SafeNav: uma tela so', 'NotAllowedError'));
    };
    Object.defineProperty(Document.prototype, 'pictureInPictureEnabled', { get: function () { return false; } });
  } catch (e) {}

  /* ---------- CSS: anuncio escondido + player nativo com a cara do app ---------- */
  var CSS = [
    'ins.adsbygoogle,iframe[id^="google_ads"],div[id^="div-gpt-ad"],[id^="taboola-"],.trc_related_container,.OUTBRAIN,',
    '[id*="popunder"],[class*="popunder"],iframe[src*="googlesyndication"],iframe[src*="doubleclick"],',
    'iframe[src*="exoclick"],iframe[src*="adsterra"],iframe[src*="juicyads"],iframe[src*="popads"]',
    '{display:none!important;visibility:hidden!important}',
    'video{accent-color:' + COR + '}',
    'video::-webkit-media-controls-panel{background-image:linear-gradient(to top,rgba(9,13,18,.92),rgba(9,13,18,0) 75%)!important}',
    'video::-webkit-media-controls-current-time-display,video::-webkit-media-controls-time-remaining-display{color:' + CLARO + '!important;font-family:"Segoe UI",system-ui,sans-serif!important;font-weight:600!important}',
    'video.__sn-teatro{position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;',
    'z-index:2147483646!important;background:#000!important;object-fit:contain!important;transform:none!important;margin:0!important}'
  ].join('');

  function quandoTiverRaiz(fn) {
    if (document.documentElement) { fn(); return; }
    var mo = new MutationObserver(function () {
      if (document.documentElement) { mo.disconnect(); fn(); }
    });
    mo.observe(document, { childList: true });
  }

  quandoTiverRaiz(function () {
    var st = document.createElement('style');
    st.setAttribute('data-safenav', '');
    st.textContent = CSS;
    (document.head || document.documentElement).appendChild(st);
  });

  /* ---------- Isolar video ----------
     Mostra um botao sobre qualquer video grande. O clique coloca SO o elemento
     <video> em tela cheia, com o controle nativo: tudo que o site poe por cima
     (anuncio, falso login, overlay de clique) fica para tras. */
  var host = null, botao = null, alvo = null, isolado = null, estado = null, teatro = false, timerEsconder = 0;

  function criarBotao() {
    if (host) return;
    host = document.createElement('sn-isolar');
    host.style.cssText = 'all:initial;position:fixed;z-index:2147483647;top:0;left:0;display:none;pointer-events:auto';
    var raiz = host.attachShadow({ mode: 'closed' });
    raiz.innerHTML =
      '<style>' +
      'button{all:unset;box-sizing:border-box;display:flex;align-items:center;gap:8px;height:34px;padding:0 14px 0 12px;' +
      'background:' + FUNDO + ';color:' + CLARO + ';font:600 13px/1 "Segoe UI",system-ui,sans-serif;letter-spacing:.01em;' +
      'cursor:pointer;clip-path:polygon(8px 0,100% 0,calc(100% - 8px) 100%,0 100%);box-shadow:0 2px 12px rgba(0,0,0,.5)}' +
      'button:hover{background:' + COR + '}' +
      'i{display:block;width:4px;height:16px;background:' + COR + ';transform:skewX(-20deg)}' +
      'button:hover i{background:' + CLARO + '}' +
      '</style><button type="button" title="Isolar video (tela cheia sem nada por cima)"><i></i>Isolar v\u00eddeo</button>';
    botao = raiz.querySelector('button');
    botao.addEventListener('click', function (ev) {
      ev.preventDefault(); ev.stopPropagation();
      if (alvo) isolar(alvo);
    }, true);
    ['pointerdown', 'mousedown', 'mouseup'].forEach(function (t) {
      botao.addEventListener(t, function (ev) { ev.stopPropagation(); }, true);
    });
    host.addEventListener('pointerenter', function () { clearTimeout(timerEsconder); });
    document.documentElement.appendChild(host);
  }

  function videoSobPonteiro(x, y) {
    var vs = document.getElementsByTagName('video');
    for (var i = 0; i < vs.length; i++) {
      var r = vs[i].getBoundingClientRect();
      if (r.width < 200 || r.height < 112) continue;
      if (x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) return vs[i];
    }
    return null;
  }

  function mostrarBotao(v) {
    criarBotao();
    if (!host.isConnected) document.documentElement.appendChild(host);
    alvo = v;
    var r = v.getBoundingClientRect();
    var x = Math.min(Math.max(r.right - 150, r.left + 8, 4), window.innerWidth - 150);
    var y = Math.min(Math.max(r.top + 10, 4), window.innerHeight - 40);
    host.style.left = x + 'px';
    host.style.top = y + 'px';
    host.style.display = 'block';
    clearTimeout(timerEsconder);
    timerEsconder = setTimeout(esconderBotao, 2500);
  }

  function esconderBotao() {
    if (host) host.style.display = 'none';
  }

  var ultimoMov = 0;
  window.addEventListener('pointermove', function (ev) {
    if (isolado) return;
    var agora = Date.now();
    if (agora - ultimoMov < 120) return;
    ultimoMov = agora;
    var v = videoSobPonteiro(ev.clientX, ev.clientY);
    if (v) mostrarBotao(v);
  }, { capture: true, passive: true });

  function isolar(v) {
    if (isolado) return;
    isolado = v;
    estado = { controls: v.controls };
    esconderBotao();
    v.controls = true;
    var p = null;
    try { p = v.requestFullscreen ? v.requestFullscreen({ navigationUI: 'hide' }) : null; } catch (e) { p = null; }
    if (p && typeof p.then === 'function') p.catch(function () { modoTeatro(v); });
    else if (!document.fullscreenElement) modoTeatro(v);
  }

  function modoTeatro(v) {
    teatro = true;
    v.classList.add('__sn-teatro');
  }

  function restaurar() {
    if (!isolado) return;
    var v = isolado;
    v.classList.remove('__sn-teatro');
    if (estado) v.controls = estado.controls;
    isolado = null; estado = null; teatro = false;
  }

  document.addEventListener('fullscreenchange', function () {
    if (isolado && !teatro && document.fullscreenElement !== isolado) restaurar();
  });

  /* Teclado enquanto isolado: espaco/K play, setas tempo/volume, M mudo, < > velocidade, Esc sai */
  window.addEventListener('keydown', function (ev) {
    var v = isolado;
    if (!v) return;
    var k = ev.key, feito = true;
    if (k === ' ' || k === 'k' || k === 'K') { if (v.paused) v.play().catch(noop); else v.pause(); }
    else if (k === 'ArrowRight') v.currentTime = Math.min((v.duration || Infinity), v.currentTime + 5);
    else if (k === 'ArrowLeft') v.currentTime = Math.max(0, v.currentTime - 5);
    else if (k === 'l' || k === 'L') v.currentTime = Math.min((v.duration || Infinity), v.currentTime + 10);
    else if (k === 'j' || k === 'J') v.currentTime = Math.max(0, v.currentTime - 10);
    else if (k === 'ArrowUp') { v.muted = false; v.volume = Math.min(1, v.volume + 0.1); }
    else if (k === 'ArrowDown') v.volume = Math.max(0, v.volume - 0.1);
    else if (k === 'm' || k === 'M') v.muted = !v.muted;
    else if (k === '>' || k === '.') v.playbackRate = Math.min(3, Math.round((v.playbackRate + 0.25) * 100) / 100);
    else if (k === '<' || k === ',') v.playbackRate = Math.max(0.25, Math.round((v.playbackRate - 0.25) * 100) / 100);
    else if (k === 'Escape' && teatro) restaurar();
    else feito = false;
    if (feito) { ev.preventDefault(); ev.stopImmediatePropagation(); }
  }, true);

  /* ---------- Limpar tela (botao da barra) ----------
     Remove o que flutua por cima da pagina: modal de "faca login para assistir",
     banner fixo, overlay de clique, cortina de cookies. Nao toca no player. */
  function temPlayer(el) {
    if (el.tagName === 'VIDEO' || el.querySelector('video')) return true;
    var fs = el.tagName === 'IFRAME' ? [el] : el.querySelectorAll('iframe');
    for (var i = 0; i < fs.length; i++) {
      var r = fs[i].getBoundingClientRect();
      if (r.width >= 320 && r.height >= 180 && (fs[i].allowFullscreen || /fullscreen/.test(fs[i].getAttribute('allow') || ''))) return true;
    }
    return false;
  }

  window.__snLimpar = function () {
    var area = window.innerWidth * window.innerHeight, removidos = 0;
    var todos = document.body ? document.body.querySelectorAll('*') : [];
    var lista = [];
    for (var i = 0; i < todos.length; i++) {
      var el = todos[i];
      if (el === host) continue;
      var cs = getComputedStyle(el);
      if (cs.position !== 'fixed' && cs.position !== 'sticky') continue;
      var r = el.getBoundingClientRect();
      var z = parseInt(cs.zIndex, 10) || 0;
      var cobre = (r.width * r.height) / area;
      if (cobre >= 0.25 || z >= 9999 || (cobre >= 0.04 && z >= 100)) lista.push(el);
    }
    lista.forEach(function (el) {
      if (!el.isConnected || temPlayer(el)) return;
      el.remove(); removidos++;
    });
    [document.documentElement, document.body].forEach(function (e) {
      if (!e) return;
      e.style.setProperty('overflow', 'auto', 'important');
      e.style.setProperty('filter', 'none', 'important');
      e.style.setProperty('pointer-events', 'auto', 'important');
    });
    var borrados = document.querySelectorAll('[style*="blur"]');
    for (var j = 0; j < borrados.length; j++) borrados[j].style.setProperty('filter', 'none', 'important');
    return removidos;
  };
})();
