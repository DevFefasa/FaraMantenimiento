/* Montacargas · detalle de solicitud (Views/Montacargas/Solicitud.cshtml).
   Los botones [data-mc-estado] piden confirmación (y comentario, obligatorio al resolver/rechazar) con SweetAlert
   y envían el formulario #formEstado (POST con antiforgery) a MontacargasController.SolicitudEstado.
   El encargado aprueba con el botón «Aprobar» (estado EN_REVISION / nombre Aprobada). */
(function () {
    'use strict';

    function iniciar() {
        var form = document.getElementById('formEstado');
        if (!form) return;
        var campoEstado = document.getElementById('estadoNuevo');
        var campoComentario = document.getElementById('estadoComentario');
        var botones = document.querySelectorAll('[data-mc-estado]');

        botones.forEach(function (btn) {
            btn.addEventListener('click', function () {
                var estado = btn.getAttribute('data-mc-estado');
                var nombre = btn.getAttribute('data-mc-nombre') || estado;
                var obligatorio = btn.getAttribute('data-mc-comentario') === '1';

                Swal.fire({
                    icon: 'question',
                    title: '¿Cambiar el estado?',
                    text: 'La solicitud pasará a «' + nombre + '».',
                    input: 'textarea',
                    inputLabel: obligatorio ? 'Comentario (obligatorio)' : 'Comentario (opcional)',
                    inputAttributes: { maxlength: '500' },
                    inputValidator: function (valor) {
                        if (obligatorio && !String(valor || '').trim()) return 'Escriba un comentario.';
                        return undefined;
                    },
                    showCancelButton: true,
                    confirmButtonText: 'Sí, cambiar',
                    cancelButtonText: 'Cancelar'
                }).then(function (r) {
                    if (!r.isConfirmed) return;
                    campoEstado.value = estado;
                    campoComentario.value = String(r.value || '').trim();
                    botones.forEach(function (b) { b.disabled = true; });
                    form.submit();
                });
            });
        });
    }

    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', iniciar);
    else iniciar();
})();
