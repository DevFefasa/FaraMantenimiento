// Pulso de actividad (cada minuto, solo con la pestaña visible) para la lista de "Conectados ahora" del ADMIN,
// y recarga de esa lista al abrir el dropdown del header (Views/Shared/Components/UsuariosConectados).
(function () {
    'use strict';
    var script = document.currentScript;
    var urlPulso = script && script.dataset.pulso;
    var urlLista = script && script.dataset.lista;
    if (!urlPulso) return;

    function pulso() {
        if (document.visibilityState !== 'visible') return;
        fetch(urlPulso, { credentials: 'same-origin', cache: 'no-store' }).catch(function () { });
    }
    setInterval(pulso, 60000);
    document.addEventListener('visibilitychange', function () {
        if (document.visibilityState === 'visible') pulso();
    });

    document.addEventListener('DOMContentLoaded', function () {
        var caja = document.querySelector('[data-fara-conectados]');
        if (!caja || !urlLista) return;
        var cuerpo = caja.querySelector('[data-fara-conectados-cuerpo]');
        caja.addEventListener('show.bs.dropdown', function () {
            fetch(urlLista, { credentials: 'same-origin', cache: 'no-store' })
                .then(function (r) { return r.ok ? r.text() : null; })
                .then(function (html) {
                    if (!html) return;
                    cuerpo.innerHTML = html;
                    var lista = cuerpo.querySelector('[data-total]');
                    var total = lista ? lista.getAttribute('data-total') : '';
                    caja.querySelectorAll('[data-fara-conectados-num],[data-fara-conectados-etiqueta]')
                        .forEach(function (el) { el.textContent = total; });
                })
                .catch(function () { });
        });
    });
})();
