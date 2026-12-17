/** Página "Mis biométricos" (Views/WebAuthn/Index): listar, registrar y eliminar. Requiere webauthn.js. */
(function (document) {
    'use strict';
    var raiz = document.getElementById('faraBio');
    if (!raiz) return;
    var urls = raiz.dataset;
    var lista = document.getElementById('faraBioLista');
    var vacio = document.getElementById('faraBioVacio');
    var tabla = document.getElementById('faraBioTabla');
    var agregar = document.getElementById('faraBioAgregar');
    var puede = false, total = 0, maximo = 0;

    function texto(id, valor) { document.getElementById(id).textContent = valor; }

    function celda(etiqueta, valor) {
        var td = document.createElement('td');
        td.setAttribute('data-label', etiqueta);
        td.textContent = valor;
        return td;
    }

    function fila(c) {
        var tr = document.createElement('tr');
        var td = document.createElement('td');
        td.className = 'fara-col-accion';
        td.setAttribute('data-label', 'Acciones');
        var b = document.createElement('button');
        b.type = 'button';
        b.className = 'btn btn-sm btn-outline-danger';
        b.setAttribute('aria-label', 'Eliminar ' + c.fcNombreDispositivo);
        b.innerHTML = '<i class="ti ti-trash me-1" aria-hidden="true"></i>Eliminar';
        b.addEventListener('click', function () { eliminar(c); });
        td.appendChild(b);
        tr.append(td, celda('Dispositivo', c.fcNombreDispositivo), celda('Registrado', c.fcCreado),
            celda('Último uso', c.fcUltimoUso || 'Sin uso'));
        return tr;
    }

    function cargar() {
        return fetch(urls.urlListar, { credentials: 'same-origin', headers: { 'X-Requested-With': 'XMLHttpRequest' }, cache: 'no-store' })
            .then(function (r) { if (r.redirected) throw new Error('sesion'); return r.json(); })
            .then(function (resp) {
                if (!resp.fbSucces) { FaraComun.mostrarMensaje(resp); return; }
                var d = resp.datos;
                puede = d.fbPuedeRegistrar;
                total = d.credenciales.length;
                maximo = d.fiMaximo;
                texto('faraBioTotal', total);
                texto('faraBioDisponibles', Math.max(0, maximo - total));
                texto('faraBioMaximo', maximo);
                lista.replaceChildren.apply(lista, d.credenciales.map(fila));
                vacio.classList.toggle('d-none', total > 0);
                tabla.classList.toggle('d-none', total === 0);
                agregar.disabled = !puede || total >= maximo;
            })
            .catch(function () {
                FaraComun.mostrarMensaje({ fbSucces: false, fcMensaje: 'No se pudieron cargar sus biométricos. Recargue la página.' });
            });
    }

    function nombreSugerido() {
        var ua = navigator.userAgent;
        if (/iphone/i.test(ua)) return 'Mi iPhone';
        if (/ipad/i.test(ua)) return 'Mi iPad';
        if (/android/i.test(ua)) return 'Mi Android';
        if (/windows/i.test(ua)) return 'Mi PC con Windows';
        if (/mac/i.test(ua)) return 'Mi Mac';
        return 'Mi dispositivo';
    }

    function registrar() {
        FaraWebAuthn.impedimento().then(function (motivo) {
            if (motivo) return FaraWebAuthn.aviso(motivo);
            return Swal.fire({
                title: 'Registrar este dispositivo',
                input: 'text',
                inputLabel: 'Nombre para reconocerlo',
                inputPlaceholder: 'Ej.: ' + nombreSugerido(),
                inputAttributes: { maxlength: 100, autocomplete: 'off' },
                showCancelButton: true,
                confirmButtonText: 'Continuar',
                cancelButtonText: 'Cancelar',
                inputValidator: function (v) { return (v || '').trim().length < 2 ? 'Escriba al menos 2 caracteres' : undefined; }
            }).then(function (r) {
                if (!r.isConfirmed) return;
                agregar.disabled = true;
                return FaraWebAuthn.registrar({ opciones: urls.urlOpciones, registrar: urls.urlRegistrar }, r.value.trim())
                    .then(function (resp) { FaraComun.mostrarMensaje(resp); return resp.fbSucces ? cargar() : null; })
                    .finally(function () { agregar.disabled = !puede || total >= maximo; });
            });
        }).catch(function () {
            FaraComun.mostrarMensaje({ fbSucces: false, fcMensaje: 'No se pudo registrar el biométrico. Intente de nuevo.' });
        });
    }

    function eliminar(c) {
        Swal.fire({
            icon: 'warning',
            title: '¿Eliminar biométrico?',
            text: 'Ya no podrá entrar con "' + c.fcNombreDispositivo + '".',
            showCancelButton: true,
            confirmButtonText: 'Eliminar',
            cancelButtonText: 'Cancelar'
        }).then(function (r) {
            if (!r.isConfirmed) return;
            return FaraWebAuthn.enviar(urls.urlEliminar + '/' + c.fiId).then(function (resp) {
                FaraComun.mostrarMensaje(resp);
                return cargar();
            });
        });
    }

    agregar.addEventListener('click', registrar);
    cargar();
    // Sin SignalR: al volver a esta pestaña (p. ej. tras registrar desde el celular) se recarga la lista.
    document.addEventListener('visibilitychange', function () {
        if (document.visibilityState === 'visible') cargar();
    });
})(document);
