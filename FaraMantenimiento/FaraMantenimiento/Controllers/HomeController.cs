using System.Diagnostics;
using FaraMantenimiento.Models;
using FM.Programacion.Constantes;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.Controllers;

[Authorize]
public class HomeController : Controller
{
    [HttpGet]
    public IActionResult Index()
    {
        // Rol solo de montacargas (operador, encargado o gerente; mig 151/157): no tiene nada más en FarajFix, va directo a su módulo.
        if (SoloMontacargas(User))
            return RedirectToAction("Index", "Montacargas");
        return View();
    }

    [HttpGet]
    [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
    public IActionResult Error() =>
        View(new ErrorViewModel { RequestId = Activity.Current?.Id ?? HttpContext.TraceIdentifier });

    /// <summary>
    /// Página para códigos HTTP sin cuerpo en navegación (UseStatusCodePagesWithReExecute).
    /// Acepta GET y POST: el re-execute conserva el método original (p. ej. POST Crear con antiforgery inválido).
    /// </summary>
    [AllowAnonymous]
    [IgnoreAntiforgeryToken]
    [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
    public IActionResult Codigo(int id)
    {
        var codigo = id is >= 400 and <= 599 ? id : StatusCodes.Status500InternalServerError;
        Response.StatusCode = codigo;

        // AJAX/JSON o peticiones sin Accept text/html: dejar la respuesta vacía, como antes.
        if (!EsNavegacionHtml(Request))
            return new StatusCodeResult(codigo);

        ViewData["Title"] = "No se pudo completar";
        ViewData["SinTarjeta"] = true;
        ViewBag.Codigo = codigo;
        ViewBag.Mensaje = codigo switch
        {
            StatusCodes.Status400BadRequest => "La página caducó, vuelva a intentarlo",
            StatusCodes.Status401Unauthorized => "Debe iniciar sesión para continuar",
            StatusCodes.Status403Forbidden => "No tiene permiso para realizar esta acción",
            StatusCodes.Status404NotFound => "No se encontró la página",
            StatusCodes.Status413PayloadTooLarge => "Los archivos superan el tamaño permitido",
            StatusCodes.Status500InternalServerError => "Ocurrió un error al procesar su solicitud",
            _ => "No se pudo completar la solicitud"
        };
        return View();
    }

    /// <summary>Navegación de página: Accept incluye text/html y no es AJAX (sin X-Requested-With).</summary>
    private static bool EsNavegacionHtml(HttpRequest request)
    {
        if (!string.IsNullOrEmpty(request.Headers.XRequestedWith))
            return false;
        var accept = request.Headers.Accept.ToString();
        return accept.Contains("text/html", StringComparison.OrdinalIgnoreCase);
    }

    /// <summary>¿Todos los permisos del usuario son de montacargas? (usado también por _Sidebar).</summary>
    public static bool SoloMontacargas(System.Security.Claims.ClaimsPrincipal user)
    {
        var permisos = user.Claims.Where(c => c.Type == Pantallas.ClaimType).Select(c => c.Value).ToList();
        return permisos.Count > 0 && permisos.All(p =>
            p == Pantallas.Montacargas || p == Pantallas.MontacargasGestion || p == Pantallas.MontacargasRevision
            || p == Pantallas.MontacargasUsuarios);
    }
}
