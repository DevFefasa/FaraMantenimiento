/* Tema claro/oscuro. Se carga en <head> sin defer, antes de los estilos, para que la página no parpadee.
   Guarda la elección en localStorage "fara.tema"; sin elección (o sin storage) queda en claro.
   Los botones llevan data-fara-tema-cambiar. */
(function () {
    'use strict';

    var CLAVE = 'fara.tema';
    var raiz = document.documentElement;

    function leer() {
        try { return localStorage.getItem(CLAVE) === 'dark' ? 'dark' : 'light'; } catch (e) { return 'light'; }
    }

    function pintarBotones() {
        var oscuro = raiz.getAttribute('data-bs-theme') === 'dark';
        var texto = oscuro ? 'Cambiar a tema claro' : 'Cambiar a tema oscuro';
        document.querySelectorAll('[data-fara-tema-cambiar]').forEach(function (btn) {
            btn.setAttribute('aria-label', texto);
            btn.title = texto;
            var icono = btn.querySelector('.ti');
            if (icono) {
                icono.classList.toggle('ti-sun', oscuro);
                icono.classList.toggle('ti-moon', !oscuro);
            }
        });
    }

    function aplicar(tema) {
        raiz.setAttribute('data-bs-theme', tema);
        pintarBotones();
    }

    raiz.setAttribute('data-bs-theme', leer());

    document.addEventListener('click', function (e) {
        var btn = e.target.closest ? e.target.closest('[data-fara-tema-cambiar]') : null;
        if (!btn) return;
        var nuevo = raiz.getAttribute('data-bs-theme') === 'dark' ? 'light' : 'dark';
        try { localStorage.setItem(CLAVE, nuevo); } catch (err) { /* sin storage: vale solo en esta página */ }
        aplicar(nuevo);
    });

    // Cambio hecho en otra pestaña, o página restaurada con "atrás".
    window.addEventListener('storage', function (e) { if (e.key === CLAVE) aplicar(leer()); });
    window.addEventListener('pageshow', function (e) { if (e.persisted) aplicar(leer()); });

    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', pintarBotones);
    else pintarBotones();
})();
