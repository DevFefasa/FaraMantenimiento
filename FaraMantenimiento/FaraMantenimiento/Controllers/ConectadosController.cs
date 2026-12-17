using FaraMantenimiento.Helpers;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.Controllers;

/// <summary>Usuarios conectados en este momento (solo ADMIN) y pulso de actividad de la página abierta.</summary>
[Authorize]
public class ConectadosController : Controller
{
    /// <summary>Pulso de wwwroot/js/fara-conectados.js. El middleware ya registró la actividad; no renueva la cookie.</summary>
    [HttpGet]
    [ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
    public IActionResult Pulso() => NoContent();

    /// <summary>Contenido del dropdown del header, recargado cada vez que se abre.</summary>
    [HttpGet]
    [ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
    public IActionResult Lista()
    {
        if (!User.IsInRole("ADMIN")) return Forbid();
        return ViewComponent("UsuariosConectados", new { soloLista = true });
    }
}
