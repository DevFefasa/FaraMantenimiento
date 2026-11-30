/* Módulo Montacargas: formulario de registro (Views/Montacargas/Nuevo) y formulario de equipo (modal/página).
   - Muestra solo la sección del tipo elegido y deshabilita las demás (no se envían ni se validan).
   - Checklist sin marcar por defecto; valida antes de enviar y lleva al primer campo pendiente.
   - Avisa cuando el registro va a crear una solicitud de montacargas (mismas reglas que MontacargasServicio.DecidirTicket).
   - Las fotos/videos (#wrapFotos) están siempre visibles: se pueden adjuntar en cualquier tipo de registro. */
(function () {
    'use strict';

    // ---------------- Formulario de registro ----------------
    function iniciarRegistro() {
        var form = document.getElementById('formMontacargas');
        if (!form) return;
        var $ = window.jQuery;
        var selMc = document.getElementById('FiMontacargasId');
        var horo = document.getElementById('FnHorometro');
        var info = document.getElementById('mcInfo');
        var ayudaHoro = document.getElementById('mcHorometroAyuda');
        var secciones = form.querySelectorAll('.fara-mc-seccion');
        var aviso = document.getElementById('avisoSolicitud');

        function tipo() {
            var r = form.querySelector('input[name="FcTipo"]:checked');
            return r ? r.value : '';
        }
        function valor(nombre) {
            var r = form.querySelector('input[name="' + nombre + '"]:checked');
            return r ? r.value : '';
        }
        function opcionMc() {
            return selMc && selMc.selectedIndex > 0 ? selMc.options[selMc.selectedIndex] : null;
        }
        function mostrar(el, si) { if (el) el.classList.toggle('d-none', !si); }

        function habilitar(contenedor, si) {
            contenedor.querySelectorAll('input, select, textarea, button').forEach(function (el) {
                if (el.closest('.fara-mc-seccion') !== contenedor) return;
                el.disabled = !si;
            });
        }

        function aplicarTipo() {
            var t = tipo();
            secciones.forEach(function (s) {
                var tipos = (s.getAttribute('data-tipo') || '').split(/\s+/);
                var visible = t && tipos.indexOf(t) >= 0;
                mostrar(s, visible);
                habilitar(s, visible);
            });

            var recepcion = t === 'RECEPCION';
            var lblResp = document.getElementById('lblResponsable');
            var lblCond = document.getElementById('lblCondicion');
            if (lblResp) lblResp.textContent = recepcion ? 'Persona que le entregó el montacargas' : 'Responsable que entrega el montacargas';
            if (lblCond) lblCond.textContent = recepcion ? 'Condición del montacargas al recibirlo' : 'Condición del montacargas al momento de la entrega';
            var wrapAut = document.getElementById('wrapAutoriza');
            if (wrapAut) {
                mostrar(wrapAut, !recepcion);
                var aut = document.getElementById('FcAutoriza');
                if (aut) { aut.disabled = recepcion || !t; aut.required = !recepcion; }
            }
            var lblHoro = document.getElementById('lblHorometro');
            if (lblHoro) lblHoro.textContent = t === 'GAS' ? 'Horómetro (antes del abastecimiento)' : 'Horómetro actual';

            prellenarTraslado();
            aplicarAnomalia();
            evaluarTicket();
        }

        function aplicarAnomalia() {
            var wrap = document.getElementById('wrapDescripcionFalla');
            var txt = document.getElementById('FcDescripcionFalla');
            var si = tipo() === 'INSPECCION' && valor('FbAnomalia') === '1';
            mostrar(wrap, si);
            if (txt) { txt.required = si; txt.disabled = !si; }
        }

        function prellenarTraslado() {
            var o = opcionMc();
            var t = tipo();
            if (!o || (t !== 'SALIDA' && t !== 'RECEPCION')) return;
            var orig = document.getElementById('FiSucursalOrigenId');
            var area = document.getElementById('FcAreaOrigen');
            if (orig && !orig.value) {
                orig.value = o.getAttribute('data-sucursal-id') || '';
                if ($) $(orig).trigger('change.select2');
            }
            if (area && !area.value) area.value = o.getAttribute('data-ubicacion') || '';
        }

        function aplicarMontacargas() {
            var o = opcionMc();
            if (!o) {
                mostrar(info, false);
                if (ayudaHoro) ayudaHoro.textContent = '';
                horo.min = 0;
                return;
            }
            var h = parseFloat(o.getAttribute('data-horometro') || '0') || 0;
            var partes = [o.getAttribute('data-sucursal')];
            if (o.getAttribute('data-ubicacion')) partes.push(o.getAttribute('data-ubicacion'));
            var html = '<i class="ti ti-map-pin"></i> ' + partes.join(' · ');
            if (o.getAttribute('data-inspeccion-hoy') === '1') html += ' · <span class="text-success">ya tiene inspección hoy</span>';
            info.innerHTML = html;
            mostrar(info, true);
            horo.min = h;
            if (ayudaHoro) ayudaHoro.textContent = h > 0 ? 'Último registrado: ' + h.toFixed(1) + ' h' : '';
            prellenarTraslado();
        }

        // Mismas reglas que MontacargasServicio.DecidirTicket
        function evaluarTicket() {
            var t = tipo(), genera = false;
            if (t === 'INSPECCION') {
                var r = valor('FcResultado');
                genera = r === 'CON_FALLA' || r === 'NO_SEGURO' || valor('FbAnomalia') === '1' ||
                    !!form.querySelector('.fara-chk-item input[value="MALO"]:checked');
            } else if (t === 'ANOMALIA') {
                genera = true;
            } else if (t === 'GAS') {
                genera = valor('FbCondicionInsegura') === '1';
            } else if (t === 'SALIDA' || t === 'RECEPCION') {
                var c = form.querySelector('input[name="FiCondicionId"]:checked');
                var cod = c ? c.getAttribute('data-codigo') : '';
                genera = cod === 'FUERA_SERVICIO' || cod === 'PENDIENTE_TALLER';
            }
            if (aviso) { aviso.classList.toggle('d-none', !genera); aviso.classList.toggle('d-flex', genera); }
            form.querySelectorAll('.fara-chk-item').forEach(function (it) {
                it.classList.toggle('fara-chk-malo', !!it.querySelector('input[value="MALO"]:checked'));
                if (it.querySelector('input:checked')) it.classList.remove('fara-chk-pendiente');
            });
        }

        function pendiente(el) {
            var item = el.closest('.fara-chk-item');
            if (item) { item.classList.add('fara-chk-pendiente'); return item; }
            var grupo = el.closest('.fara-mc-opciones, .fara-mc-lista, .fara-mc-zonas, .fara-mc-tipos');
            return grupo || el;
        }

        function validar() {
            var t = tipo();
            var primero = null, faltan = 0;
            function marcar(el) { faltan++; var x = pendiente(el); if (!primero) primero = x; }

            if (!selMc.value) marcar(selMc);
            var h = parseFloat(horo.value);
            if (isNaN(h) || h < 0) marcar(horo);
            else if (h < parseFloat(horo.min || '0')) {
                FaraComun.mostrarMensaje({ fbSucces: false, fcMensaje: 'El horómetro no puede ser menor al último registrado (' + parseFloat(horo.min).toFixed(1) + ' h).' });
                horo.focus();
                return false;
            }
            if (!valor('FcTurno')) marcar(form.querySelector('input[name="FcTurno"]'));
            if (!t) marcar(form.querySelector('input[name="FcTipo"]'));

            // Requeridos visibles (radios por grupo de nombre; resto por valor)
            var vistos = {};
            form.querySelectorAll('[required]').forEach(function (el) {
                if (el.disabled || el.closest('.d-none')) return;
                if (el.type === 'radio') {
                    if (vistos[el.name]) return;
                    vistos[el.name] = 1;
                    if (!form.querySelector('input[name="' + CSS.escape(el.name) + '"]:checked')) marcar(el);
                } else if (!String(el.value || '').trim()) {
                    marcar(el);
                }
            });
            if (t === 'ANOMALIA' && !form.querySelector('input[name="Zonas"]:checked')) marcar(form.querySelector('input[name="Zonas"]'));

            if (faltan > 0) {
                FaraComun.mostrarMensaje({ fbSucces: false, fcMensaje: faltan === 1 ? 'Falta 1 campo obligatorio por completar.' : 'Faltan ' + faltan + ' campos obligatorios por completar.' });
                if (primero && primero.scrollIntoView) primero.scrollIntoView({ behavior: 'smooth', block: 'center' });
                return false;
            }
            return true;
        }

        form.addEventListener('change', function (e) {
            var n = e.target.name;
            if (n === 'FcTipo') aplicarTipo();
            else if (n === 'FbAnomalia') { aplicarAnomalia(); evaluarTicket(); }
            else evaluarTicket();
        });
        if ($) $(selMc).on('change', aplicarMontacargas); else selMc.addEventListener('change', aplicarMontacargas);

        form.addEventListener('submit', function (e) {
            if (!form.dataset.confirmado) {
                e.preventDefault();
                if (!validar()) return;
                var malos = form.querySelectorAll('.fara-chk-item input[value="MALO"]:checked:not(:disabled)').length;
                Swal.fire({
                    icon: 'question',
                    title: '¿Está seguro de guardar?',
                    text: (malos ? 'Puntos con falla: ' + malos + '. ' : '') + 'Revise lo que marcó: después de guardar ya no se puede cambiar.',
                    showCancelButton: true,
                    confirmButtonText: 'Sí, guardar',
                    cancelButtonText: 'Regresar a revisar'
                }).then(function (r) {
                    if (!r.isConfirmed) return;
                    form.dataset.confirmado = '1';
                    form.requestSubmit();
                });
                return;
            }
            var btn = document.getElementById('btnGuardarMc');
            if (btn) { btn.disabled = true; btn.innerHTML = '<span class="spinner-border spinner-border-sm me-1"></span>Guardando...'; }
        });

        aplicarMontacargas();
        aplicarTipo();
    }

    // ---------------- Formulario de equipo ----------------
    function iniciarEquipo(root) {
        var datos = root.querySelector('#mc-ubicaciones');
        var suc = root.querySelector('#EqSucursalId');
        var ubi = root.querySelector('#EqUbicacionId');
        var act = root.querySelector('#EqActivoId');
        if (!datos || !suc || !ubi || !act) return;
        var ubicaciones = JSON.parse(datos.textContent || '[]');
        var activos = JSON.parse((root.querySelector('#mc-activos') || {}).textContent || '[]');
        var $ = window.jQuery;

        function llenar(sel, lista, actual) {
            sel.innerHTML = '<option value="">(Opcional)</option>';
            lista.forEach(function (x) {
                var o = document.createElement('option');
                o.value = x.FiId; o.textContent = x.FcNombre;
                if (String(x.FiId) === String(actual)) o.selected = true;
                sel.appendChild(o);
            });
            if ($) $(sel).trigger('change.select2');
        }
        function filtrar() {
            var s = suc.value;
            llenar(ubi, ubicaciones.filter(function (u) { return String(u.FiSucursalId) === String(s); }), ubi.getAttribute('data-actual') || ubi.value);
            llenar(act, activos.filter(function (a) { return String(a.FiSucursalId) === String(s); }), act.getAttribute('data-actual') || act.value);
            ubi.removeAttribute('data-actual'); act.removeAttribute('data-actual');
        }
        if ($) $(suc).on('change', filtrar); else suc.addEventListener('change', filtrar);
        filtrar();
    }

    function conectarModal() {
        var el = document.getElementById('faraModal');
        if (!el) return false;
        el.addEventListener('fara:modal-cargado', function () { iniciarEquipo(el); });
        return true;
    }

    function iniciar() {
        iniciarRegistro();
        iniciarEquipo(document);
        if (!conectarModal()) {
            var obs = new MutationObserver(function () { if (conectarModal()) obs.disconnect(); });
            obs.observe(document.body, { childList: true });
        }
    }

    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', iniciar);
    else iniciar();
})();
