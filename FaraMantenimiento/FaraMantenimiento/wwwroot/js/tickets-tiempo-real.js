/**
 * Tiempo real de tickets (SignalR, Hubs/TicketsHub).
 * - Tickets/Detalle/{id}: se une al grupo del ticket. Tickets (listado): se une al grupo general.
 * - Al recibir "TicketCambiado": si no hay modal abierto ni formulario con cambios, recarga la página;
 *   si los hay, muestra un aviso "Actualizar".
 * - Los POST AJAX de esta pestaña llevan X-Fara-Pestana: el aviso del cambio propio se ignora (la pestaña ya se recarga sola).
 */
(function (window, document, $) {
    'use strict';
    var signalR = window.signalR;
    var script = document.currentScript;
    if (!signalR || !script) return;

    var pagina = document.querySelector('[data-page="tickets-detalle"], [data-page="tickets-lista"]');
    if (!pagina) return;
    var esDetalle = pagina.getAttribute('data-page') === 'tickets-detalle';
    var ticketId = 0;
    if (esDetalle) {
        var m = /\/Tickets\/Detalle\/(\d+)/i.exec(window.location.pathname);
        ticketId = parseInt(m ? m[1] : (new URLSearchParams(window.location.search).get('id') || '0'), 10);
        if (!ticketId) return;
    }

    var pestana = Math.random().toString(36).slice(2) + Date.now().toString(36);
    if ($) {
        $(document).ajaxSend(function (e, xhr, opts) {
            if (!opts.crossDomain) xhr.setRequestHeader('X-Fara-Pestana', pestana);
        });
    }

    var sucio = false;
    var navegando = false;
    document.addEventListener('input', function (e) {
        if (e.target && e.target.closest && e.target.closest('form')) sucio = true;
    }, true);
    document.addEventListener('submit', function (e) {
        if (!e.defaultPrevented) navegando = true;
    });
    window.addEventListener('beforeunload', function () { navegando = true; });

    function ocupado() {
        return sucio
            || !!document.querySelector('.modal.show, .offcanvas.show')
            || !!(window.Swal && window.Swal.isVisible && window.Swal.isVisible());
    }

    var aviso = null;
    function mostrarAviso() {
        if (aviso) return;
        aviso = document.createElement('div');
        aviso.className = 'alert alert-info shadow d-flex align-items-center gap-2 mb-0 py-2 px-3';
        aviso.setAttribute('role', 'status');
        aviso.style.cssText = 'position:fixed;bottom:1rem;left:50%;transform:translateX(-50%);z-index:2000;max-width:calc(100% - 2rem)';
        var texto = document.createElement('span');
        texto.textContent = esDetalle ? 'Este ticket cambió.' : 'Hay tickets con cambios.';
        var btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'btn btn-primary btn-sm';
        btn.textContent = 'Actualizar';
        btn.addEventListener('click', function () { window.location.reload(); });
        aviso.appendChild(texto);
        aviso.appendChild(btn);
        document.body.appendChild(aviso);
    }

    var temporizador = null;
    function alCambiar(d) {
        d = d || {};
        if (esDetalle && d.fiTicketId !== ticketId) return;
        if (d.pestana && d.pestana === pestana) return;
        if (navegando) return;
        clearTimeout(temporizador);
        // Agrupa varios avisos seguidos (p. ej. prioridad + categoría) en una sola recarga.
        temporizador = setTimeout(function () {
            if (navegando) return;
            if (ocupado()) mostrarAviso(); else window.location.reload();
        }, 800);
    }

    var conexion = new signalR.HubConnectionBuilder()
        .withUrl(script.getAttribute('data-hub') || '/hubs/tickets')
        .withAutomaticReconnect()
        .configureLogging(signalR.LogLevel.Warning)
        .build();
    conexion.on('TicketCambiado', alCambiar);

    function unirse() {
        return esDetalle ? conexion.invoke('UnirseTicket', ticketId) : conexion.invoke('UnirseListados');
    }
    // Al reconectar cambia el id de conexión y se pierden los grupos.
    conexion.onreconnected(function () { unirse().catch(function () { }); });

    function iniciar() {
        conexion.start().then(unirse).catch(function () { setTimeout(iniciar, 15000); });
    }
    iniciar();
})(window, document, window.jQuery);
