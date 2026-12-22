namespace FM.Programacion.Servicios.Tickets;

/// <summary>
/// Aviso en tiempo real de que un ticket cambió (lo implementa la capa Web con SignalR).
/// La implementación no debe lanzar: un fallo del aviso nunca revierte la operación ya guardada.
/// </summary>
public interface INotificadorTickets
{
    Task TicketCambiadoAsync(int fiTicketId);
}
