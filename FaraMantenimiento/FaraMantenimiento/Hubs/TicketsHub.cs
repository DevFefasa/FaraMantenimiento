using System.Security.Claims;
using FaraMantenimiento.Helpers;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;

namespace FaraMantenimiento.Hubs;

/// <summary>
/// Tiempo real de tickets: el Detalle se une a "ticket-{id}" (solo si el usuario puede ver ese ticket)
/// y los listados a "tickets". El servidor solo envía el id; cada página vuelve a pedir sus datos con sus permisos.
/// </summary>
[Authorize]
public class TicketsHub : Hub
{
    public const string Ruta = "/hubs/tickets";
    public const string GrupoListados = "tickets";
    public const string EventoCambio = "TicketCambiado";
    public static string GrupoTicket(int fiTicketId) => $"ticket-{fiTicketId}";

    private readonly TicketServicio _tickets;

    public TicketsHub(TicketServicio tickets) => _tickets = tickets;

    public async Task<bool> UnirseTicket(int fiTicketId)
    {
        var user = Context.User;
        var uid = user == null ? 0 : AppAccess.UsuarioId(user) ?? 0;
        if (uid <= 0 || fiTicketId <= 0) return false;
        var (det, _) = await _tickets.ObtenerAsync(fiTicketId, uid, user!.FindFirstValue(ClaimTypes.Role), Context.ConnectionAborted);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return false;
        await Groups.AddToGroupAsync(Context.ConnectionId, GrupoTicket(fiTicketId));
        return true;
    }

    public Task UnirseListados() => Groups.AddToGroupAsync(Context.ConnectionId, GrupoListados);
}
