using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Fido2NetLib;
using Fido2NetLib.Objects;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Seguridad;
using FM.OrigenDatos.Repositorios;
using FM.Programacion.Opciones;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace FM.Programacion.Servicios;

/// <summary>Biométricos (WebAuthn): registro, entrada y administración. El reto vive 5 minutos y sirve una sola vez.</summary>
public class WebAuthnServicio
{
    private const string MensajeEntrada = "No se pudo entrar con biométricos. Entre con su usuario y contraseña.";
    private const string MensajeRegistro = "No se pudo registrar el biométrico. Intente de nuevo.";
    private const string MensajeSinConfigurar = "El ingreso con biométricos no está configurado en este servidor.";
    private const string MensajeClavePropia = "Para registrar un biométrico debe entrar con su clave personal. Cierre sesión y vuelva a entrar.";
    private const string PrefijoReto = "webauthn-reto:";
    private static readonly TimeSpan VidaReto = TimeSpan.FromMinutes(5);

    private readonly IFido2 _fido2;
    private readonly WebAuthnRepositorio _repo;
    private readonly SeguridadServicio _seguridad;
    private readonly IMemoryCache _cache;
    private readonly WebAuthnOptions _opciones;
    private readonly ILogger<WebAuthnServicio> _log;

    public WebAuthnServicio(IFido2 fido2, WebAuthnRepositorio repo, SeguridadServicio seguridad, IMemoryCache cache,
        IOptions<WebAuthnOptions> opciones, ILogger<WebAuthnServicio> log)
    {
        _fido2 = fido2;
        _repo = repo;
        _seguridad = seguridad;
        _cache = cache;
        _opciones = opciones.Value;
        _log = log;
    }

    public bool Habilitado => _opciones.Habilitado;

    private sealed class Reto
    {
        private int _usado;
        public required string Opciones { get; init; }
        /// <summary>Usuario que registra; null en el reto de entrada.</summary>
        public int? FiUsuarioId { get; init; }
        public string FcNombreDispositivo { get; init; } = "";
        public bool Consumir() => Interlocked.Exchange(ref _usado, 1) == 0;
    }

    private static RespuestaSp Error(int codigo, string mensaje) => new() { FiCodigo = codigo, FcMensaje = mensaje, FbSucces = false };
    private static RespuestaSp Ok() => new() { FiCodigo = 200, FcMensaje = "OK", FbSucces = true };

    private string GuardarReto(Reto reto)
    {
        var id = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        _cache.Set(PrefijoReto + id, reto, VidaReto);
        return id;
    }

    /// <summary>Saca el reto de la caché antes de verificar. Con dos peticiones a la vez solo una lo obtiene.</summary>
    private Reto? TomarReto(string? id)
    {
        if (string.IsNullOrEmpty(id) || id.Length != 64) return null;
        if (!_cache.TryGetValue(PrefijoReto + id, out Reto? reto) || reto == null) return null;
        _cache.Remove(PrefijoReto + id);
        return reto.Consumir() ? reto : null;
    }

    private static JsonElement AJson(string json)
    {
        using var doc = JsonDocument.Parse(json);
        return doc.RootElement.Clone();
    }

    public Task<(RespuestaSp Cabecera, List<UsuarioCredencialModelo> Credenciales, List<WebAuthnResumenModelo> Resumen)> ListarAsync(
        int fiUsuarioId, CancellationToken ct = default) => _repo.ListarAsync(fiUsuarioId, ct);

    /// <param name="clavePropia">La sesión se inició con clave propia, AD o biométrico (nunca con la maestra o una temporal).</param>
    public async Task<(RespuestaSp Cabecera, string RetoId, JsonElement Opciones)> IniciarRegistroAsync(
        int fiUsuarioId, string fcUsuario, string? fcNombreDispositivo, bool clavePropia, CancellationToken ct = default)
    {
        if (!Habilitado) return (Error(503, MensajeSinConfigurar), "", default);
        if (!clavePropia) return (Error(403, MensajeClavePropia), "", default);

        var nombre = (fcNombreDispositivo ?? "").Trim();
        if (nombre.Length is < 2 or > 100)
            return (Error(400, "El nombre del dispositivo debe tener entre 2 y 100 caracteres."), "", default);

        var (cab, credenciales, resumenes) = await _repo.ListarAsync(fiUsuarioId, ct);
        if (!cab.FbSucces) return (cab, "", default);
        var resumen = resumenes.FirstOrDefault() ?? new WebAuthnResumenModelo();
        if (!resumen.FbPuedeRegistrar) return (Error(403, "Primero debe crear su clave personal."), "", default);
        if (credenciales.Count >= resumen.FiMaximo)
            return (Error(409, $"Solo puede tener {resumen.FiMaximo} biométricos. Elimine uno para agregar otro."), "", default);

        var json = _fido2.RequestNewCredential(new RequestNewCredentialParams
        {
            User = new Fido2User
            {
                Id = Encoding.UTF8.GetBytes(fiUsuarioId.ToString(CultureInfo.InvariantCulture)),
                Name = fcUsuario,
                DisplayName = fcUsuario
            },
            ExcludeCredentials = credenciales
                .Select(c => new PublicKeyCredentialDescriptor(DeBase64Url(c.FcCredencialId))).ToList(),
            AuthenticatorSelection = new AuthenticatorSelection
            {
                AuthenticatorAttachment = AuthenticatorAttachment.Platform,
                ResidentKey = ResidentKeyRequirement.Required,
                UserVerification = UserVerificationRequirement.Required
            },
            AttestationPreference = AttestationConveyancePreference.None
        }).ToJson();

        var id = GuardarReto(new Reto { Opciones = json, FiUsuarioId = fiUsuarioId, FcNombreDispositivo = nombre });
        return (Ok(), id, AJson(json));
    }

    public async Task<RespuestaSp> CompletarRegistroAsync(
        int fiUsuarioId, string? retoId, JsonElement respuesta, bool clavePropia, string? ip, CancellationToken ct = default)
    {
        if (!Habilitado) return Error(503, MensajeSinConfigurar);
        var reto = TomarReto(retoId);
        if (!clavePropia) return Error(403, MensajeClavePropia);
        if (reto == null || reto.FiUsuarioId != fiUsuarioId)
            return Error(400, "La solicitud venció. Intente de nuevo.");

        string credencialId, llave, transportes;
        long contador;
        try
        {
            var datos = respuesta.Deserialize<AuthenticatorAttestationRawResponse>() ?? throw new JsonException();
            var cred = await _fido2.MakeNewCredentialAsync(new MakeNewCredentialParams
            {
                AttestationResponse = datos,
                OriginalOptions = CredentialCreateOptions.FromJson(reto.Opciones),
                // La unicidad la garantiza la llave única de usuariocredencial (sp_webauthn_guardar devuelve 409).
                IsCredentialIdUniqueToUserCallback = (_, _) => Task.FromResult(true)
            }, ct);
            credencialId = ABase64Url(cred.Id);
            llave = Convert.ToBase64String(cred.PublicKey);
            contador = cred.SignCount;
            transportes = string.Join(",", (cred.Transports ?? []).Select(t => t.ToString().ToLowerInvariant()));
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            _log.LogWarning("Registro biométrico rechazado. Usuario {FiUsuarioId}, IP {Ip}, motivo {Motivo}",
                fiUsuarioId, ip, Motivo(ex));
            return Error(400, MensajeRegistro);
        }
        if (credencialId.Length > 512) return Error(400, MensajeRegistro);

        var resp = await _repo.GuardarAsync(credencialId, llave, contador, reto.FcNombreDispositivo,
            transportes.Length is 0 or > 100 ? "internal" : transportes, fiUsuarioId, ct);
        if (resp.FbSucces) await _seguridad.RegistrarBiometricoAsync(fiUsuarioId, null, "BIOMETRICO_ALTA", ip, ct);
        return resp;
    }

    public (RespuestaSp Cabecera, string RetoId, JsonElement Opciones) IniciarEntrada()
    {
        if (!Habilitado) return (Error(503, MensajeSinConfigurar), "", default);
        // Sin lista de credenciales: no se pregunta ni se revela ningún usuario.
        var json = _fido2.GetAssertionOptions(new GetAssertionOptionsParams
        {
            AllowedCredentials = [],
            UserVerification = UserVerificationRequirement.Required
        }).ToJson();
        var id = GuardarReto(new Reto { Opciones = json });
        return (Ok(), id, AJson(json));
    }

    /// <summary>Verifica la firma. El mensaje de error es siempre el mismo; el motivo solo va al log.</summary>
    public async Task<(RespuestaSp Cabecera, UsuarioModelo? Usuario)> CompletarEntradaAsync(
        string? retoId, JsonElement respuesta, string? ip, CancellationToken ct = default)
    {
        if (!Habilitado) return (Error(503, MensajeSinConfigurar), null);

        (RespuestaSp, UsuarioModelo?) Rechazar(string motivo, int? fiUsuarioId = null)
        {
            _log.LogWarning("Entrada biométrica rechazada. Motivo {Motivo}, usuario {FiUsuarioId}, IP {Ip}", motivo, fiUsuarioId, ip);
            return (Error(401, MensajeEntrada), null);
        }

        var reto = TomarReto(retoId);
        if (reto == null || reto.FiUsuarioId != null) return Rechazar("reto inválido o vencido");

        AuthenticatorAssertionRawResponse datos;
        try
        {
            datos = respuesta.Deserialize<AuthenticatorAssertionRawResponse>() ?? throw new JsonException();
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            return Rechazar("respuesta ilegible");
        }
        // Sin userHandle la librería no compara el dueño: se exige siempre (las credenciales son residentes).
        if (datos.RawId is not { Length: > 0 and <= 384 } || datos.Response?.UserHandle is not { Length: > 0 })
            return Rechazar("respuesta incompleta");

        var resp = await _repo.ObtenerAsync(ABase64Url(datos.RawId), ct);
        if (!resp.FbSucces || resp.Datos.FirstOrDefault() is not { } cred)
            return Rechazar("credencial o usuario no disponible");

        uint contador;
        try
        {
            var dueno = Encoding.UTF8.GetBytes(cred.FiUsuarioId.ToString(CultureInfo.InvariantCulture));
            var resultado = await _fido2.MakeAssertionAsync(new MakeAssertionParams
            {
                AssertionResponse = datos,
                OriginalOptions = AssertionOptions.FromJson(reto.Opciones),
                StoredPublicKey = Convert.FromBase64String(cred.FcLlavePublica),
                StoredSignatureCounter = (uint)cred.FiContadorFirmas,
                IsUserHandleOwnerOfCredentialIdCallback = (p, _) =>
                    Task.FromResult(p.UserHandle.AsSpan().SequenceEqual(dueno))
            }, ct);
            contador = resultado.SignCount;
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            return Rechazar("firma no válida: " + Motivo(ex), cred.FiUsuarioId);
        }

        var usuario = await _seguridad.UsuarioParaBiometricoAsync(cred.FiUsuarioId, ct);
        if (usuario == null) return Rechazar("usuario inactivo o bloqueado", cred.FiUsuarioId);

        var uso = await _repo.UsarAsync(cred.FiId, contador, cred.FiUsuarioId, ct);
        if (!uso.FbSucces) return Rechazar("contador de firmas", cred.FiUsuarioId);

        await _seguridad.RegistrarBiometricoAsync(usuario.FiId, usuario.FcUsuario, "LOGIN_OK", ip, ct);
        return (Ok(), usuario);
    }

    public async Task<RespuestaSp> DesactivarAsync(int fiId, int fiUsuarioId, string? ip, CancellationToken ct = default)
    {
        var resp = await _repo.DesactivarAsync(fiId, fiUsuarioId, ct);
        if (resp.FbSucces) await _seguridad.RegistrarBiometricoAsync(fiUsuarioId, null, "BIOMETRICO_BAJA", ip, ct);
        return resp;
    }

    /// <summary>Motivo para el log sin el texto de la excepción (podría traer datos enviados por el cliente).</summary>
    private static string Motivo(Exception ex) =>
        ex is Fido2VerificationException { Code: var codigo } ? codigo.ToString() : ex.GetType().Name;

    private static string ABase64Url(byte[] datos) =>
        Convert.ToBase64String(datos).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    private static byte[] DeBase64Url(string texto)
    {
        var s = texto.Replace('-', '+').Replace('_', '/');
        return Convert.FromBase64String(s.PadRight(s.Length + (4 - s.Length % 4) % 4, '='));
    }
}
