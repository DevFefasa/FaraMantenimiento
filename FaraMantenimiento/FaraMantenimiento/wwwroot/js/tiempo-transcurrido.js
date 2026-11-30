/*
 * Tiempo transcurrido legible: "1 año 2 meses 1 sem 3 d 4 h 12 min 5 s".
 * Solo muestra las unidades que no son cero (si pasó menos de una hora: minutos y segundos).
 * Uso: <span class="js-transcurrido" data-desde="2026-11-23T16:58:00" [data-hasta="..."]></span>
 *  - Sin data-hasta se actualiza cada segundo (ticket abierto).
 *  - data-ahora en <body> o en el elemento corrige la diferencia entre el reloj del servidor y el del equipo.
 */
(function () {
    'use strict';

    function plural(n, uno, varios) { return n + ' ' + (n === 1 ? uno : varios); }

    // Suma meses sin desbordar: 31 ene + 1 mes = 28/29 feb (no 3 mar).
    function sumarMeses(f, n) {
        var r = new Date(f.getTime());
        var dia = r.getDate();
        r.setDate(1);
        r.setMonth(r.getMonth() + n);
        var ultimo = new Date(r.getFullYear(), r.getMonth() + 1, 0).getDate();
        r.setDate(Math.min(dia, ultimo));
        return r;
    }

    function formatear(desde, hasta) {
        if (hasta < desde) hasta = new Date(desde.getTime());
        // Años y meses por calendario (no por 30 días) para que coincidan con la fecha.
        var meses = (hasta.getFullYear() - desde.getFullYear()) * 12 + (hasta.getMonth() - desde.getMonth());
        var base = sumarMeses(desde, meses);
        while (meses > 0 && base > hasta) { meses--; base = sumarMeses(desde, meses); }
        var anios = Math.floor(meses / 12); meses = meses % 12;

        var resto = Math.floor((hasta - base) / 1000);
        var sem = Math.floor(resto / 604800); resto -= sem * 604800;
        var d = Math.floor(resto / 86400); resto -= d * 86400;
        var h = Math.floor(resto / 3600); resto -= h * 3600;
        var min = Math.floor(resto / 60);
        var s = resto - min * 60;

        var partes = [];
        if (anios) partes.push(plural(anios, 'año', 'años'));
        if (meses) partes.push(plural(meses, 'mes', 'meses'));
        if (sem) partes.push(sem + ' sem');
        if (d) partes.push(d + ' d');
        if (h) partes.push(h + ' h');
        if (min) partes.push(min + ' min');
        if (s || !partes.length) partes.push(s + ' s');
        return partes.join(' ');
    }

    function fecha(txt) { return txt ? new Date(txt) : null; }

    var desfase = 0; // servidor - equipo, en ms
    var ahoraSrv = document.body && document.body.getAttribute('data-ahora');
    function iniciarDesfase(el) {
        var a = (el && el.getAttribute('data-ahora')) || ahoraSrv;
        if (a) { var f = fecha(a); if (!isNaN(f)) desfase = f.getTime() - Date.now(); ahoraSrv = null; }
    }

    function pintar(el) {
        var desde = fecha(el.getAttribute('data-desde'));
        if (!desde || isNaN(desde)) return;
        var hasta = fecha(el.getAttribute('data-hasta')) || new Date(Date.now() + desfase);
        el.textContent = formatear(desde, hasta);
    }

    function todo() {
        var els = document.querySelectorAll('.js-transcurrido');
        if (!els.length) return;
        iniciarDesfase(els[0]);
        els.forEach(pintar);
        var vivos = Array.prototype.filter.call(els, function (e) { return !e.getAttribute('data-hasta'); });
        if (vivos.length) setInterval(function () { vivos.forEach(pintar); }, 1000);
    }

    window.FaraTiempo = { formatear: formatear };
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', todo); else todo();
})();
