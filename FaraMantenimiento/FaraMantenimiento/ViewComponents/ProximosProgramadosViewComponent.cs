using System.Security.Claims;
using FaraMantenimiento.Helpers;
using FM.OrigenDatos.Modelos.Tickets;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.ViewComponents;

/// <summary>Modelo de la tarjeta "Próximos trabajos programados".</summary>
public class ProximosProgramadosVista
{
    public List<TicketProgramadoModelo> Trabajos { get; set; } = new();
    public bool VeTodos { get; set; }
    public int Dias { get; set; }
}

/// <summary>
/// Mig 133: tarjeta de próximos trabajos programados (Inicio y Dashboard).
/// Mantenimiento/Jefatura/ADMIN (o TICKET_TODOS/TICKET_BANDEJA) ven todos; el solicitante, los suyos y los de su sucursal.
/// </summary>
public class ProximosProgramadosViewComponent : ViewComponent
{
    private readonly TicketServicio _tickets;

    public ProximosProgramadosViewComponent(TicketServicio tickets) => _tickets = tickets;

    public async Task<IViewComponentResult> InvokeAsync(int? sucursalId = null, int dias = 30, int limite = 8)
    {
        try
        {
            var user = HttpContext?.User;
            if (user?.Identity?.IsAuthenticated != true) return Content(string.Empty);
            var uid = AppAccess.UsuarioId(user) ?? 0;
            if (uid <= 0) return Content(string.Empty);

            var rol = user.FindFirstValue(ClaimTypes.Role);
            var verTodos = VeTodos(user) || TicketServicio.VeTodosLosProgramados(rol);
            var lista = await _tickets.ProgramadosAsync(uid, rol, verTodos, sucursalId, dias, limite, HttpContext?.RequestAborted ?? default);
            return View(new ProximosProgramadosVista { Trabajos = lista, VeTodos = verTodos, Dias = dias });
        }
        catch
        {
            return Content(string.Empty);
        }
    }

    /// <summary>Quien atiende tickets (bandeja o todos) ve todos los programados.</summary>
    public static bool VeTodos(ClaimsPrincipal user) =>
        user.HasClaim(AppAccess.PermisoClaim, "TICKET_BANDEJA") || user.HasClaim(AppAccess.PermisoClaim, "TICKET_TODOS");
}
