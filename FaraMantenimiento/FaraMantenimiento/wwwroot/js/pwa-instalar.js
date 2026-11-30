/**
 * Instalar FaraFix como app (PWA) en Windows (Chrome/Edge), Android (Chrome) e iPhone (Safari: instrucciones).
 * Basado en AppNominaExternaFF (Views/Account/Login.cshtml): beforeinstallprompt + appinstalled + "Ahora no".
 *
 * Marcado:
 *   [data-fara-instalar]          botón/enlace que instala (se oculta solo si la app ya está instalada).
 *   #faraInstalarAviso            tarjeta del login: visible si la app no está instalada.
 *   [data-fara-instalar-cerrar]   "Ahora no" (oculta la tarjeta en esta sesión del navegador).
 * Sin beforeinstallprompt, "Instalar" muestra los pasos según el navegador; sin HTTPS explica que hace falta.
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
    function cerradoEnSesion() {
        try { return sessionStorage.getItem(CLAVE_CERRADO) === '1'; } catch (e) { return false; }
    }

    var estado = { prompt: null, instalada: false };
    window.FaraPwa = estado;

    window.addEventListener('beforeinstallprompt', function (e) {
        e.preventDefault();
        estado.prompt = e;
        pintar();
    });
    window.addEventListener('appinstalled', function () {
        estado.prompt = null;
        estado.instalada = true;
        pintar();
        if (window.FaraComun && FaraComun.toast) FaraComun.toast(true, 'FaraFix quedó instalada en este dispositivo');
    });

    function pintar() {
        var visible = !estado.instalada && !instalada();
        document.querySelectorAll('[data-fara-instalar]').forEach(function (el) {
            el.classList.toggle('d-none', !visible);
        });
        aviso = aviso || document.getElementById('faraInstalarAviso');
        if (!aviso) return;
        aviso.hidden = !visible || cerradoEnSesion();
        var txt = aviso.querySelector('[data-fara-instalar-texto]');
        if (!txt) return;
        if (!window.isSecureContext) txt.textContent = 'Para instalarla hace falta entrar por HTTPS.';
        else if (/^(localhost|127\.0\.0\.1)$/i.test(location.hostname)) {
            txt.textContent = 'Está en localhost: la app instalada abrirá localhost. Para el teléfono, instale desde la dirección pública.';
        }
    }

    function pasos() {
        var ua = navigator.userAgent || '';
        if (esIos()) {
            return [/crios|fxios|edgios/i.test(ua) ? 'Toque el botón <strong>Compartir</strong> del navegador (o abra esta página en Safari).'
                : 'Toque el botón <strong>Compartir</strong> <span aria-hidden="true">(cuadro con flecha ↑)</span> en la barra de Safari.',
                'Elija <strong>"Agregar a inicio"</strong>.',
                'Toque <strong>Agregar</strong>. FaraFix aparecerá en su pantalla de inicio.'];
        }
        if (/android/i.test(ua)) {
            return ['Abra el menú <strong>⋮</strong> del navegador (Chrome o Edge).',
                'Elija <strong>"Instalar aplicación"</strong> o <strong>"Agregar a la pantalla principal"</strong>.',
                'Confirme con <strong>Instalar</strong>.'];
        }
        if (/edg\//i.test(ua)) {
            return ['Abra el menú <strong>⋯</strong> de Edge (arriba a la derecha).',
                'Elija <strong>Más herramientas → Aplicaciones → Instalar este sitio como una aplicación</strong>.',
                'Confirme con <strong>Instalar</strong>.'];
        }
        if (/chrome\//i.test(ua)) {
            return ['Busque el ícono <strong>Instalar</strong> al final de la barra de direcciones, o abra el menú <strong>⋮</strong>.',
                'En el menú elija <strong>Enviar, guardar y compartir → Instalar página como aplicación</strong>.',
                'Confirme con <strong>Instalar</strong>.'];
        }
        return ['Abra esta misma dirección en <strong>Chrome</strong> o <strong>Edge</strong>.', 'Toque <strong>Instalar</strong> en esta tarjeta.'];
    }

    function mostrarPasos() {
        if (!window.Swal) return;
        if (!window.isSecureContext) {
            Swal.fire({
                icon: 'info', title: 'Se necesita HTTPS',
                text: 'Está entrando por una dirección sin HTTPS y el navegador no permite instalar la aplicación. ' +
                    'Entre por la dirección https:// del sistema e intente de nuevo.',
                confirmButtonText: 'Entendido'
            });
            return;
        }
        Swal.fire({
            title: 'Instalar FaraFix',
            html: '<ol class="text-start mb-0 ps-3"><li class="mb-2">' + pasos().join('</li><li class="mb-2">') + '</li></ol>' +
                '<p class="small text-muted mt-3 mb-0">Si no aparece la opción, es posible que FaraFix ya esté instalada.</p>',
            confirmButtonText: 'Entendido'
        });
    }

    function instalar() {
        if (!estado.prompt) { mostrarPasos(); return; }
        var p = estado.prompt;
        estado.prompt = null; // el navegador solo permite usarlo una vez
        p.prompt();
        p.userChoice.then(pintar, pintar);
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
