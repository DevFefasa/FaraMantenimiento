/**
 * Biométricos (WebAuthn): utilidades comunes y botón "Entrar con biométricos" del login (#faraBioEntrar).
 * Los POST envían el antiforgery en el encabezado RequestVerificationToken. Requiere fara-comun.js y SweetAlert2.
 */
(function (window, document) {
    'use strict';

    function aBase64Url(buffer) {
        var texto = '';
        new Uint8Array(buffer).forEach(function (b) { texto += String.fromCharCode(b); });
        return btoa(texto).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    }

    function aBuffer(base64url) {
        var b64 = base64url.replace(/-/g, '+').replace(/_/g, '/');
        var crudo = atob(b64 + '==='.slice((b64.length + 3) % 4));
        return Uint8Array.from(crudo, function (c) { return c.charCodeAt(0); }).buffer;
    }

    function conIds(lista) {
        return (lista || []).map(function (c) { return Object.assign({}, c, { id: aBuffer(c.id) }); });
    }

    function credencialAJson(cred) {
        var r = cred.response;
        var json = {
            id: cred.id,
            rawId: aBase64Url(cred.rawId),
            type: cred.type,
            clientExtensionResults: {},
            response: { clientDataJSON: aBase64Url(r.clientDataJSON) }
        };
        if (r.attestationObject) {
            json.response.attestationObject = aBase64Url(r.attestationObject);
            json.response.transports = ['internal'];
        } else {
            json.response.authenticatorData = aBase64Url(r.authenticatorData);
            json.response.signature = aBase64Url(r.signature);
            json.response.userHandle = r.userHandle ? aBase64Url(r.userHandle) : null;
        }
        return json;
    }

    /** POST JSON. Siempre devuelve la respuesta estándar, también si el servidor no contesta JSON. */
    function enviar(url, datos) {
        return fetch(url, {
            method: 'POST',
            credentials: 'same-origin',
            headers: {
                'Content-Type': 'application/json',
                'X-Requested-With': 'XMLHttpRequest',
                'RequestVerificationToken': FaraComun.antiforgeryToken()
            },
            body: JSON.stringify(datos || {})
        }).then(function (r) {
            if (r.status === 429) return fallo('Demasiados intentos. Espere unos minutos e intente de nuevo.');
            if (r.status === 400) return fallo('La página venció. Recárguela e intente de nuevo.');
            if (r.redirected || (r.headers.get('content-type') || '').indexOf('json') < 0) {
                return fallo('Su sesión venció o el servidor no respondió. Recargue la página.');
            }
            return r.json();
        }, function () { return fallo('No hay conexión con el servidor.'); });
    }

    function fallo(mensaje) { return { fiCodigo: 400, fcMensaje: mensaje, fbSucces: false }; }

    /** Devuelve '' si se puede usar; si no, la explicación para el usuario. */
    function impedimento() {
        if (!window.isSecureContext) {
            // Sin HTTPS el navegador no los permite; al usuario solo se le dice que no están disponibles.
            return Promise.resolve('El ingreso con biométricos no está disponible en este momento.');
        }
        if (!window.PublicKeyCredential || !navigator.credentials) {
            return Promise.resolve('Este navegador no permite usar biométricos. Use Chrome, Edge o Safari actualizado.');
        }
        var f = PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable;
        return (f ? f.call(PublicKeyCredential) : Promise.resolve(true)).catch(function () { return false; }).then(function (ok) {
            return ok ? '' : 'Este dispositivo no tiene huella, rostro o PIN configurado (Windows Hello, Face ID o bloqueo de pantalla).';
        });
    }

    function textoError(e, accion) {
        switch (e && e.name) {
            case 'NotAllowedError': return 'Se canceló o venció el tiempo. Intente de nuevo.';
            case 'InvalidStateError': return 'Este dispositivo ya está registrado.';
            case 'SecurityError': return 'Esta dirección no está autorizada para usar biométricos.';
            default: return 'No se pudo ' + accion + ' con este dispositivo.';
        }
    }

    function registrar(urls, nombre) {
        return enviar(urls.opciones, { nombreDispositivo: nombre }).then(function (ini) {
            if (!ini.fbSucces) return ini;
            var o = Object.assign({}, ini.datos.opciones);
            o.challenge = aBuffer(o.challenge);
            o.user = Object.assign({}, o.user, { id: aBuffer(o.user.id) });
            o.excludeCredentials = conIds(o.excludeCredentials);
            return navigator.credentials.create({ publicKey: o }).then(function (cred) {
                return enviar(urls.registrar, { retoId: ini.datos.retoId, respuesta: credencialAJson(cred) });
            }).catch(function (e) { return fallo(textoError(e, 'registrar')); });
        });
    }

    function entrar(urls, extra) {
        return enviar(urls.opciones).then(function (ini) {
            if (!ini.fbSucces) return ini;
            var o = Object.assign({}, ini.datos.opciones);
            o.challenge = aBuffer(o.challenge);
            o.allowCredentials = conIds(o.allowCredentials);
            return navigator.credentials.get({ publicKey: o }).then(function (cred) {
                return enviar(urls.entrar, Object.assign({ retoId: ini.datos.retoId, respuesta: credencialAJson(cred) }, extra));
            }).catch(function (e) { return fallo(textoError(e, 'entrar')); });
        });
    }

    function aviso(texto) {
        return Swal.fire({ icon: 'info', title: 'Biométricos', text: texto, confirmButtonText: 'Entendido' });
    }

    window.FaraWebAuthn = { enviar: enviar, impedimento: impedimento, registrar: registrar, aviso: aviso };

    document.addEventListener('DOMContentLoaded', function () {
        var btn = document.getElementById('faraBioEntrar');
        if (!btn) return;
        var icono = btn.querySelector('.ti');
        function ocupado(si) {
            btn.disabled = si;
            btn.setAttribute('aria-busy', si ? 'true' : 'false');
            icono.className = si ? 'ti ti-loader-2 auth-girar' : 'ti ti-fingerprint';
        }
        btn.addEventListener('click', function () {
            ocupado(true);
            impedimento().then(function (motivo) {
                if (motivo) { ocupado(false); aviso(motivo); return; }
                var returnUrl = document.getElementById('ReturnUrl');
                var recordar = document.getElementById('Recordar');
                return entrar({ opciones: btn.dataset.urlOpciones, entrar: btn.dataset.urlEntrar }, {
                    recordar: !!(recordar && recordar.checked),
                    returnUrl: returnUrl ? returnUrl.value : null
                }).then(function (resp) {
                    if (resp.fbSucces) { window.location.assign(resp.datos.url); return; }
                    ocupado(false);
                    FaraComun.mostrarMensaje(resp);
                });
            }).catch(function () {
                ocupado(false);
                FaraComun.mostrarMensaje(fallo('No se pudo entrar con biométricos. Entre con su usuario y contraseña.'));
            });
        });
        window.addEventListener('pageshow', function (e) { if (e.persisted) ocupado(false); });
    });
})(window, document);
