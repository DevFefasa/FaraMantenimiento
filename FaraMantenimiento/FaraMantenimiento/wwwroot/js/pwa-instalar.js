/**
 * Instalar FaraFix como app (PWA) en Windows (Chrome/Edge), Android (Chrome) e iPhone (Safari: instrucciones).
 * Basado en AppNominaExternaFF (Views/Account/Login.cshtml): beforeinstallprompt + appinstalled + "Ahora no".
 *
 * Marcado:
 *   [data-fara-instalar]          botón/enlace que instala (se oculta si no se puede instalar o ya está instalada).
 *   #faraInstalarAviso            tarjeta opcional (login) que se muestra cuando se puede instalar.
 *   [data-fara-instalar-cerrar]   "Ahora no" (oculta la tarjeta en esta sesión).
 * Se carga en <head> para no perder el evento beforeinstallprompt. Registra el service worker.
 */
(function (window, document) {
    'use strict';
    var CLAVE_CERRADO = 'farafix.pwa.aviso.cerrado';
    var aviso = null;

    function instalada() {
        return window.matchMedia('(display-mode: standalone)').matches ||
            window.navigator.standalone === true ||
            document.referrer.indexOf('android-app://') === 0;
    }
    function esIos() {
        var ua = navigator.userAgent || '';
        return /iphone|ipad|ipod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    }
    function esSafariIos() {
        var ua = navigator.userAgent || '';
        return esIos() && /safari/i.test(ua) && !/crios|fxios|edgios/i.test(ua);
    }
    function cerradoEnSesion() {
        try { return sessionStorage.getItem(CLAVE_CERRADO) === '1'; } catch (e) { return false; }
    }

    var estado = { prompt: null, modo: 'ninguno' }; // modo: ninguno | nativo | ios
    window.FaraPwa = estado;

    window.addEventListener('beforeinstallprompt', function (e) {
        e.preventDefault();
        estado.prompt = e;
        estado.modo = 'nativo';
        pintar();
    });
    window.addEventListener('appinstalled', function () {
        estado.prompt = null;
        estado.modo = 'ninguno';
        pintar();
        if (window.FaraComun && FaraComun.toast) FaraComun.toast(true, 'FaraFix quedó instalada en este dispositivo');
    });

    function pintar() {
        if (instalada()) estado.modo = 'ninguno';
        else if (estado.modo === 'ninguno' && esSafariIos()) estado.modo = 'ios';
        var visible = estado.modo !== 'ninguno';
        document.querySelectorAll('[data-fara-instalar]').forEach(function (el) {
            el.classList.toggle('d-none', !visible);
        });
        aviso = aviso || document.getElementById('faraInstalarAviso');
        if (aviso) {
            aviso.hidden = !visible || cerradoEnSesion();
            var txt = aviso.querySelector('[data-fara-instalar-texto]');
            if (txt) {
                txt.textContent = estado.modo === 'ios'
                    ? 'En iPhone: toque Compartir y luego "Agregar a inicio".'
                    : 'Ábrala desde el escritorio o la pantalla de inicio, como una app.';
            }
        }
    }

    function instruccionesIos() {
        var html = '<ol class="text-start mb-0 ps-3">' +
            '<li class="mb-2">Toque el botón <strong>Compartir</strong> <span aria-hidden="true">(cuadro con flecha ↑)</span> en la barra de Safari.</li>' +
            '<li class="mb-2">Elija <strong>"Agregar a inicio"</strong>.</li>' +
            '<li>Toque <strong>Agregar</strong>. FaraFix aparecerá en su pantalla de inicio.</li></ol>';
        if (window.Swal) Swal.fire({ title: 'Instalar FaraFix', html: html, confirmButtonText: 'Entendido' });
        else window.alert('En Safari: Compartir → "Agregar a inicio" → Agregar.');
    }

    function instalar() {
        if (estado.modo === 'ios') { instruccionesIos(); return; }
        if (!estado.prompt) return;
        var p = estado.prompt;
        estado.prompt = null;
        p.prompt();
        p.userChoice.then(function (r) {
            if (r && r.outcome !== 'accepted') { estado.prompt = null; estado.modo = 'ninguno'; }
            pintar();
        }).catch(function () { pintar(); });
    }

    document.addEventListener('click', function (e) {
        var btn = e.target.closest && e.target.closest('[data-fara-instalar]');
        if (btn) { e.preventDefault(); instalar(); return; }
        var cerrar = e.target.closest && e.target.closest('[data-fara-instalar-cerrar]');
        if (cerrar) {
            try { sessionStorage.setItem(CLAVE_CERRADO, '1'); } catch (err) { }
            if (aviso) aviso.hidden = true;
        }
    });

    document.addEventListener('DOMContentLoaded', pintar);

    if ('serviceWorker' in navigator) {
        window.addEventListener('load', function () {
            navigator.serviceWorker.register('/sw.js').catch(function () { /* sin HTTPS no se registra */ });
        });
    }
})(window, document);
