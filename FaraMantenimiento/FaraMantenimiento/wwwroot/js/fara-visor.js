/**
 * Visor de fotos y videos en un modal de pantalla completa, con carrusel.
 * Uso: un contenedor [data-fara-galeria] con enlaces <a data-fara-foto="imagen|video" data-nombre="..." href="url">.
 * Se pasa deslizando el dedo, con las flechas, el teclado o las miniaturas. "Atrás" en el teléfono cierra el visor.
 */
(function () {
    'use strict';
    var el, pista, tira, items = [], actual = -1, ancho = 0, enHistorial = false, previo = null;
    var suave = !matchMedia('(prefers-reduced-motion: reduce)').matches;

    function nodo(tag, clase) {
        var n = document.createElement(tag);
        if (clase) n.className = clase;
        return n;
    }
    function q(s) { return el.querySelector(s); }

    function crear() {
        if (el) return;
        el = nodo('div', 'modal fade fara-visor');
        el.tabIndex = -1;
        el.setAttribute('aria-label', 'Fotos y videos');
        el.innerHTML =
            '<div class="modal-dialog modal-fullscreen"><div class="modal-content">' +
            '<div class="fara-visor-barra"><span class="fara-visor-cuenta" aria-live="polite"></span>' +
            '<span class="fara-visor-nombre text-truncate"></span>' +
            '<a class="fara-visor-btn fara-visor-descarga" aria-label="Descargar" title="Descargar"><i class="ti ti-download" aria-hidden="true"></i></a>' +
            '<button type="button" class="fara-visor-btn" data-bs-dismiss="modal" aria-label="Cerrar" title="Cerrar"><i class="ti ti-x" aria-hidden="true"></i></button></div>' +
            '<div class="fara-visor-zona"><div class="fara-visor-pista"></div>' +
            '<button type="button" class="fara-visor-btn fara-visor-flecha fara-visor-ant" aria-label="Anterior"><i class="ti ti-chevron-left" aria-hidden="true"></i></button>' +
            '<button type="button" class="fara-visor-btn fara-visor-flecha fara-visor-sig" aria-label="Siguiente"><i class="ti ti-chevron-right" aria-hidden="true"></i></button></div>' +
            '<div class="fara-visor-tira"></div></div></div>';
        document.body.appendChild(el);
        pista = q('.fara-visor-pista');
        tira = q('.fara-visor-tira');

        q('.fara-visor-ant').addEventListener('click', function () { ir(actual - 1, suave); });
        q('.fara-visor-sig').addEventListener('click', function () { ir(actual + 1, suave); });
        pista.addEventListener('scroll', function () {
            // Si el ancho acaba de cambiar (giro del teléfono), manda el ResizeObserver.
            if (pista.clientWidth && pista.clientWidth === ancho) marcar(Math.round(pista.scrollLeft / ancho));
        }, { passive: true });
        el.addEventListener('keydown', function (e) {
            if (e.target.tagName === 'VIDEO') return;
            if (e.key === 'ArrowLeft') { e.preventDefault(); ir(actual - 1, suave); }
            if (e.key === 'ArrowRight') { e.preventDefault(); ir(actual + 1, suave); }
        });
        // Al abrir y al girar el teléfono se centra la misma foto.
        new ResizeObserver(function () {
            if (!pista.clientWidth || pista.clientWidth === ancho || actual < 0) return;
            ancho = pista.clientWidth;
            pista.scrollLeft = actual * ancho;
        }).observe(pista);
        el.addEventListener('hidden.bs.modal', function () {
            pista.textContent = '';
            tira.textContent = '';
            actual = -1;
            ancho = 0;
            if (enHistorial) { enHistorial = false; history.back(); }
            volver();
        });
        window.addEventListener('popstate', function () {
            if (!enHistorial) return;
            enHistorial = false;
            bootstrap.Modal.getOrCreateInstance(el).hide();
        });
        // Durante la animación de entrada Bootstrap ignora hide(): si ya tocaron "Atrás", se cierra al terminar.
        el.addEventListener('shown.bs.modal', function () {
            if (!enHistorial) bootstrap.Modal.getOrCreateInstance(el).hide();
        });
    }

    // Si se abrió desde otro modal, se vuelve a él.
    function volver() {
        var p = previo;
        previo = null;
        if (p) bootstrap.Modal.getOrCreateInstance(p).show();
    }

    function cargar(i) {
        var hoja = pista.children[i], it = items[i];
        if (!hoja || hoja.firstChild) return;
        var m = nodo(it.tipo === 'video' ? 'video' : 'img');
        if (it.tipo === 'video') { m.controls = true; m.playsInline = true; m.preload = 'metadata'; }
        else m.alt = it.nombre;
        m.onerror = function () { hoja.textContent = 'No se pudo mostrar. Use el botón de descargar.'; };
        m.src = it.url;
        hoja.appendChild(m);
    }

    function marcar(i) {
        if (i === actual || !items[i]) return;
        actual = i;
        [i, i + 1, i - 1].forEach(cargar);
        pista.querySelectorAll('video').forEach(function (v) { if (v.parentNode !== pista.children[i]) v.pause(); });
        q('.fara-visor-cuenta').textContent = items.length > 1 ? (i + 1) + ' de ' + items.length : '';
        q('.fara-visor-nombre').textContent = items[i].nombre;
        q('.fara-visor-descarga').href = items[i].url;
        q('.fara-visor-ant').disabled = i === 0;
        q('.fara-visor-sig').disabled = i === items.length - 1;
        Array.prototype.forEach.call(tira.children, function (b, n) { b.setAttribute('aria-current', n === i ? 'true' : 'false'); });
        var mini = tira.children[i];
        if (mini) tira.scrollLeft = mini.offsetLeft - (tira.clientWidth - mini.offsetWidth) / 2;
        // Un botón deshabilitado pierde el foco y con él las flechas del teclado.
        if (el.classList.contains('show') && (document.activeElement === document.body || document.activeElement.disabled)) el.focus();
    }

    function ir(i, animar) {
        if (items[i]) pista.scrollTo({ left: i * pista.clientWidth, behavior: animar ? 'smooth' : 'auto' });
    }

    function abrir(enlaces, inicio) {
        crear();
        if (el.classList.contains('show')) return;
        items = enlaces.map(function (a) { return { url: a.href, tipo: a.dataset.faraFoto, nombre: a.dataset.nombre || '' }; });
        pista.textContent = '';
        tira.textContent = '';
        actual = -1;
        ancho = 0;
        items.forEach(function (it, i) {
            pista.appendChild(nodo('div', 'fara-visor-hoja'));
            if (items.length < 2) return;
            var b = nodo('button', 'fara-visor-mini');
            b.type = 'button';
            b.setAttribute('aria-label', (it.tipo === 'video' ? 'Video ' : 'Foto ') + (i + 1));
            if (it.tipo === 'video') b.appendChild(nodo('i', 'ti ti-player-play'));
            else { var m = nodo('img'); m.alt = ''; m.src = it.url; b.appendChild(m); }
            b.addEventListener('click', function () { ir(i, false); });
            tira.appendChild(b);
        });
        tira.classList.toggle('d-none', items.length < 2);
        marcar(inicio);
        history.pushState({ faraVisor: 1 }, '');
        enHistorial = true;
        // Dos modales abiertos se pelean el foco: el otro se oculta mientras se ve la foto.
        previo = document.querySelector('.modal.show');
        if (!previo) { bootstrap.Modal.getOrCreateInstance(el).show(); return; }
        previo.addEventListener('hidden.bs.modal', function () {
            setTimeout(function () {
                if (enHistorial) bootstrap.Modal.getOrCreateInstance(el).show();
                else volver();
            });
        }, { once: true });
        bootstrap.Modal.getOrCreateInstance(previo).hide();
    }

    document.addEventListener('click', function (e) {
        var a = e.target.closest && e.target.closest('a[data-fara-foto]');
        if (!a || e.ctrlKey || e.metaKey || e.shiftKey || !window.bootstrap) return;
        e.preventDefault();
        var cont = a.closest('[data-fara-galeria]') || a.parentNode;
        var enlaces = Array.prototype.slice.call(cont.querySelectorAll('a[data-fara-foto]'));
        abrir(enlaces, enlaces.indexOf(a));
    });
})();
