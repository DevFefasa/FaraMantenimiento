using FaraMantenimiento.Helpers;
using FaraMantenimiento.Models;
using FM.OrigenDatos.Conexion;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace FaraMantenimiento.Controllers;

/// <summary>Biométricos: página "Mis biométricos" y entrada. Los POST llevan el antiforgery en el encabezado RequestVerificationToken.</summary>
[Authorize]
[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
[RequestSizeLimit(65_536)]
public class WebAuthnController : Controller
{
    private readonly WebAuthnServicio _webAuthn;
    private readonly SesionUsuario _sesion;

    public WebAuthnController(WebAuthnServicio webAuthn, SesionUsuario sesion)
    {
        _webAuthn = webAuthn;
        _sesion = sesion;
    }

    private string? Ip => HttpContext.Connection.RemoteIpAddress?.ToString();
    private int FiUsuarioId => AppAccess.UsuarioId(User) ?? 0;
    private bool ClavePropia => User.HasClaim(AppAccess.ClavePropiaClaim, "1");

    private IActionResult Responder(RespuestaSp r, object? datos = null) =>
        Json(new { r.FiCodigo, r.FcMensaje, r.FbSucces, r.FjData, datos });

    private IActionResult SolicitudInvalida() =>
        Responder(new RespuestaSp { FiCodigo = 400, FcMensaje = "La solicitud no es válida.", FbSucces = false });

    [HttpGet]
    public IActionResult Index([FromServices] IConfiguration config)
    {
        ViewBag.ClavePropia = ClavePropia;
        ViewBag.Habilitado = _webAuthn.Habilitado;
        if (!_webAuthn.Habilitado && User.IsInRole("ADMIN"))
            ViewBag.Diagnostico = DiagnosticoFido2(config);
        return View();
    }

    /// <summary>
    /// Solo ADMIN y solo si está deshabilitado: qué ve el proceso de la sección Fido2 (dominio y orígenes no son secretos).
    /// Los nombres van entre [ ] para que se noten espacios de más.
    /// </summary>
    private static List<string> DiagnosticoFido2(IConfiguration config)
    {
        var lineas = new List<string>
        {
            $"Fido2:ServerDomain = [{config["Fido2:ServerDomain"]}]",
            $"Fido2:Origins = [{string.Join(", ", config.GetSection("Fido2:Origins").GetChildren().Select(c => c.Value))}]"
        };
        var vars = Environment.GetEnvironmentVariables().Keys.Cast<object>().Select(k => k.ToString() ?? "")
            .Where(k => k.Contains("fido", StringComparison.OrdinalIgnoreCase)).OrderBy(k => k).ToList();
        lineas.Add(vars.Count == 0
            ? "El proceso no recibió ninguna variable de entorno con «Fido»."
            : "Variables con «Fido» que recibió el proceso: " + string.Join(", ", vars.Select(v => $"[{v}]")));
        lineas.Add($"Proceso: {Environment.ProcessPath} · Carpeta: {AppContext.BaseDirectory}");
        return lineas;
    }

    [HttpGet]
    public async Task<IActionResult> Listar(CancellationToken ct)
    {
        var (cab, credenciales, resumenes) = await _webAuthn.ListarAsync(FiUsuarioId, ct);
        var resumen = resumenes.FirstOrDefault();
        return Responder(cab, new
        {
            fiMaximo = resumen?.FiMaximo ?? 0,
            fbPuedeRegistrar = _webAuthn.Habilitado && ClavePropia && resumen?.FbPuedeRegistrar == true,
            credenciales = credenciales.Select(c => new
            {
                c.FiId,
                c.FcNombreDispositivo,
                fcCreado = c.FdCreado.ToString("dd/MM/yyyy HH:mm"),
                fcUltimoUso = c.FdUltimoUso?.ToString("dd/MM/yyyy HH:mm")
            })
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> RegistrarOpciones([FromBody] WebAuthnRegistroInicio? modelo, CancellationToken ct)
    {
        if (modelo == null || !ModelState.IsValid) return SolicitudInvalida();
        var (cab, retoId, opciones) = await _webAuthn.IniciarRegistroAsync(
            FiUsuarioId, User.Identity?.Name ?? "", modelo.NombreDispositivo, ClavePropia, ct);
        return Responder(cab, cab.FbSucces ? new { retoId, opciones } : null);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Registrar([FromBody] WebAuthnRespuesta? modelo, CancellationToken ct)
    {
        if (modelo == null || !ModelState.IsValid) return SolicitudInvalida();
        return Responder(await _webAuthn.CompletarRegistroAsync(FiUsuarioId, modelo.RetoId, modelo.Respuesta, ClavePropia, Ip, ct));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Eliminar(int id, CancellationToken ct) =>
        Responder(await _webAuthn.DesactivarAsync(id, FiUsuarioId, Ip, ct));

    [HttpPost, AllowAnonymous, ValidateAntiForgeryToken, EnableRateLimiting(AppAccess.PoliticaReto)]
    public IActionResult EntrarOpciones()
    {
        var (cab, retoId, opciones) = _webAuthn.IniciarEntrada();
        return Responder(cab, cab.FbSucces ? new { retoId, opciones } : null);
    }

    [HttpPost, AllowAnonymous, ValidateAntiForgeryToken, EnableRateLimiting(AppAccess.PoliticaLogin)]
    public async Task<IActionResult> Entrar([FromBody] WebAuthnRespuesta? modelo, CancellationToken ct)
    {
        if (modelo == null || !ModelState.IsValid) return SolicitudInvalida();
        var (cab, usuario) = await _webAuthn.CompletarEntradaAsync(modelo.RetoId, modelo.Respuesta, Ip, ct);
        if (!cab.FbSucces || usuario == null) return Responder(cab);

        await _sesion.IniciarAsync(HttpContext, usuario, modelo.Recordar, esLocal: false, clavePropia: true);
        return Responder(cab, new { url = SesionUsuario.Destino(Url, modelo.ReturnUrl) });
    }
}
