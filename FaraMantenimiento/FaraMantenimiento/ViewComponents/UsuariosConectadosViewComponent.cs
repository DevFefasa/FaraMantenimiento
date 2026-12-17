using FaraMantenimiento.Helpers;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.ViewComponents;

/// <summary>Modelo del dropdown de usuarios conectados.</summary>
public class UsuariosConectadosVista
{
    public List<UsuarioConectado> Usuarios { get; set; } = new();
    public int? YoId { get; set; }
}

/// <summary>Botón del header con los usuarios conectados ahora. Solo lo ve el rol ADMIN.</summary>
public class UsuariosConectadosViewComponent : ViewComponent
{
    private readonly UsuariosConectados _conectados;

    public UsuariosConectadosViewComponent(UsuariosConectados conectados) => _conectados = conectados;

    public IViewComponentResult Invoke(bool soloLista = false)
    {
        var user = HttpContext?.User;
        if (user?.Identity?.IsAuthenticated != true || !user.IsInRole("ADMIN"))
            return Content(string.Empty);

        var vista = new UsuariosConectadosVista { Usuarios = _conectados.Listar(), YoId = AppAccess.UsuarioId(user) };
        return View(soloLista ? "Lista" : "Default", vista);
    }
}
