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

    /// <summary>¿Todos los permisos del usuario son de montacargas? (usado también por _Sidebar).</summary>
    public static bool SoloMontacargas(System.Security.Claims.ClaimsPrincipal user)
    {
        var permisos = user.Claims.Where(c => c.Type == Pantallas.ClaimType).Select(c => c.Value).ToList();
        return permisos.Count > 0 && permisos.All(p =>
            p == Pantallas.Montacargas || p == Pantallas.MontacargasGestion || p == Pantallas.MontacargasRevision
            || p == Pantallas.MontacargasUsuarios);
    }
}
