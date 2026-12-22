using FM.Programacion.Servicios.Tickets;
using Microsoft.AspNetCore.SignalR;

namespace FaraMantenimiento.Hubs;

/// <summary>
/// Implementación SignalR de INotificadorTickets. Envía { fiTicketId, pestana }: "pestana" es la cabecera
/// X-Fara-Pestana de la petición que hizo el cambio, para que esa misma pestaña no se recargue dos veces.
/// </summary>
public class NotificadorTicketsSignalR : INotificadorTickets
{
    public const string CabeceraPestana = "X-Fara-Pestana";

    private readonly IHubContext<TicketsHub> _hub;
    private readonly IHttpContextAccessor _http;
    private readonly ILogger<NotificadorTicketsSignalR> _log;

    public NotificadorTicketsSignalR(IHubContext<TicketsHub> hub, IHttpContextAccessor http, ILogger<NotificadorTicketsSignalR> log)
    {
        _hub = hub;
        _http = http;
        _log = log;
    }

    public async Task TicketCambiadoAsync(int fiTicketId)
    {
        try
        {
            string? pestana = _http.HttpContext?.Request.Headers[CabeceraPestana].ToString();
            if (string.IsNullOrEmpty(pestana) || pestana.Length > 64) pestana = null;
            var datos = new { fiTicketId, pestana };
            await _hub.Clients.Group(TicketsHub.GrupoTicket(fiTicketId)).SendAsync(TicketsHub.EventoCambio, datos);
            await _hub.Clients.Group(TicketsHub.GrupoListados).SendAsync(TicketsHub.EventoCambio, datos);
        }
        catch (Exception ex)
        {
            _log.LogWarning(ex, "No se pudo avisar en tiempo real el cambio del ticket {TicketId}", fiTicketId);
        }
    }
}
