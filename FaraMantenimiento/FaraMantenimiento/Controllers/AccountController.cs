using FaraMantenimiento.Helpers;
using FaraMantenimiento.Models;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace FaraMantenimiento.Controllers;

public class AccountController : Controller
{
    private readonly SeguridadServicio _seguridad;
    private readonly SesionUsuario _sesion;

    public AccountController(SeguridadServicio seguridad, SesionUsuario sesion)
    {
        _seguridad = seguridad;
        _sesion = sesion;
    }

    private string? Ip => HttpContext.Connection.RemoteIpAddress?.ToString();

    [HttpGet, AllowAnonymous]
    public async Task<IActionResult> Login(string? returnUrl = null, CancellationToken ct = default)
    {
        if (User.Identity?.IsAuthenticated == true)
            return RedirectToAction("Index", "Home");

        // Sesión del Portal FEFASA (fefasa_sso): entra sin pedir clave si el hub lo reconoce.
        var token = SesionCompartida.Leer(Request);
        if (token != null)
        {
            var (resultado, usuario) = await _seguridad.UsuarioDesdePortalAsync(token, Ip, ct);
            if (resultado == SeguridadServicio.ResultadoPortal.TokenInvalido)
                SesionCompartida.Borrar(Response);
            else if (resultado == SeguridadServicio.ResultadoPortal.Ok && usuario != null)
            {
                await _sesion.IniciarAsync(HttpContext, usuario, recordar: false, esLocal: false, clavePropia: true);
                return Redirect(SesionUsuario.Destino(Url, returnUrl));
            }
        }

        return View(new LoginViewModel { ReturnUrl = returnUrl });
    }

    [HttpPost, AllowAnonymous, ValidateAntiForgeryToken, EnableRateLimiting(AppAccess.PoliticaLogin)]
    public async Task<IActionResult> Login(LoginViewModel model)
    {
        if (!ModelState.IsValid) return View(model);

        var (cab, usuario, debeCrearClave, entroPorLocal) = await _seguridad.AutenticarAsync(model.Usuario, model.Contrasena, Ip);
        if (!cab.FbSucces || usuario == null)
        {
            TempData["Error"] = string.IsNullOrWhiteSpace(cab.FcMensaje)
                ? "Usuario o contraseña incorrectos."
                : cab.FcMensaje;
            return View(model);
        }

        // EsLocal solo si entró por clave local o maestra (permite "Cambiar clave").
        await _sesion.IniciarAsync(HttpContext, usuario, model.Recordar,
            esLocal: entroPorLocal || debeCrearClave, clavePropia: !debeCrearClave);

        // Deja también la sesión del portal (fefasa_sso) para que el portal y los otros módulos lo reconozcan.
        // Si el hub no acepta estas credenciales o no responde, FaraFix entra igual.
        if (!debeCrearClave && await _seguridad.TokenPortalAsync(model.Usuario, model.Contrasena) is { } hub)
            SesionCompartida.Guardar(Response, hub.Token, hub.Minutos);

        // Clave maestra / temporal: debe crear o cambiar su clave.
        if (debeCrearClave)
        {
            TempData["Info"] = "Debe crear o cambiar su clave personal antes de continuar.";
            return RedirectToAction(nameof(CambiarClave));
        }

        return Redirect(SesionUsuario.Destino(Url, model.ReturnUrl));
    }

    [Authorize, HttpGet]
    public async Task<IActionResult> CambiarClave(CancellationToken ct)
    {
        var nombre = User.Identity?.Name ?? "";
        var debe = await _seguridad.UsuarioDebeCambiarClaveAsync(nombre, ct);
        var sinClave = await _seguridad.UsuarioLocalSinClaveAsync(nombre, ct);
        if (!User.HasClaim(AppAccess.EsLocalClaim, "1") && (sinClave || !debe))
        {
            TempData["Info"] = "Los usuarios de dominio cambian su clave en Active Directory.";
            return RedirectToAction("Index", "Home");
        }
        ViewData["Title"] = "Cambiar clave";
        ViewBag.SinClave = sinClave || debe;
        return View();
    }

    [Authorize, HttpPost, ValidateAntiForgeryToken, EnableRateLimiting(AppAccess.PoliticaLogin)]
    public async Task<IActionResult> CambiarClave(string? claveActual, string claveNueva, string claveConfirmacion, CancellationToken ct)
    {
        // Quien entró por dominio y no tiene clave local no puede crear una: seguiría entrando aunque lo den de baja en AD.
        if (!User.HasClaim(AppAccess.EsLocalClaim, "1")
            && await _seguridad.UsuarioLocalSinClaveAsync(User.Identity?.Name ?? "", ct))
        {
            TempData["Info"] = "Los usuarios de dominio cambian su clave en Active Directory.";
            return RedirectToAction("Index", "Home");
        }

        var fiId = AppAccess.UsuarioId(User) ?? 0;
        var resp = await _seguridad.CambiarClavePropiaAsync(fiId, claveActual, claveNueva ?? "", claveConfirmacion ?? "", Ip, ct);
        if (!resp.FbSucces)
        {
            TempData["Error"] = resp.FcMensaje;
            return RedirectToAction(nameof(CambiarClave));
        }
        TempData["Exito"] = resp.FcMensaje;
        if (!User.HasClaim(AppAccess.ClavePropiaClaim, "1"))
        {
            // Entró con clave maestra o temporal: vuelve a entrar con la suya.
            await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
            return RedirectToAction(nameof(Login));
        }
        return RedirectToAction("Index", "Home");
    }

    // Sin validación antifalsificación: si la sesión ya venció, el token del formulario era del usuario
    // anterior y fallaba con HTTP 400. Cerrar sesión no expone nada y la cookie Lax no viaja en POST de otros sitios.
    [AllowAnonymous, HttpPost, IgnoreAntiforgeryToken]
    public async Task<IActionResult> Logout()
    {
        var fiId = AppAccess.UsuarioId(User);
        if (fiId != null)
            await _seguridad.RegistrarLogoutAsync(fiId, User.Identity?.Name, Ip);
        HttpContext.RequestServices.GetRequiredService<UsuariosConectados>().Quitar(fiId);
        await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
        // Cierra también la sesión del portal; si no, el login volvería a entrar solo con fefasa_sso.
        SesionCompartida.Borrar(Response);
        return RedirectToAction(nameof(Login));
    }

    [AllowAnonymous, HttpGet, ActionName("Logout")]
    public IActionResult LogoutGet() =>
        User.Identity?.IsAuthenticated == true
            ? RedirectToAction("Index", "Home")
            : RedirectToAction(nameof(Login));

    [Authorize, HttpGet]
    public IActionResult AccessDenied()
    {
        Response.StatusCode = 403;
        return View();
    }
}
