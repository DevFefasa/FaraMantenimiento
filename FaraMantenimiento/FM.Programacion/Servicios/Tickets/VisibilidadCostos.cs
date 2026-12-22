using System.Text.RegularExpressions;
using FM.Programacion.Constantes;

namespace FM.Programacion.Servicios.Tickets;

/// <summary>
/// Petición 2026-12-22: el rol SOLICITANTE no ve costos (mano de obra, materiales, proveedor, presupuestos)
/// ni los materiales SAP del ticket; solo el trabajo realizado.
/// Callers: TicketsController (Detalle, búsquedas SAP), AdjuntosController (cotizaciones y órdenes de compra).
/// </summary>
public static class VisibilidadCostos
{
    public static bool PuedeVerCostos(string? rol) =>
        !string.Equals(rol, Roles.Solicitante, StringComparison.OrdinalIgnoreCase);

    /// <summary>Etapas de adjunto con montos: cotización del proveedor y orden de compra.</summary>
    public static bool EsEtapaConCostos(string? etapa) =>
        string.Equals(etapa, AdjuntoServicio.EtapaCotizacion, StringComparison.OrdinalIgnoreCase)
        || string.Equals(etapa, AdjuntoServicio.EtapaCompra, StringComparison.OrdinalIgnoreCase);

    // "Presupuesto enviado a jefatura: L 1,234.56 (Proveedor)" → "Presupuesto enviado a jefatura (Proveedor)".
    private static readonly Regex Monto = new(@":?\s*L\s?\d[\d,]*(\.\d+)?", RegexOptions.Compiled);

    /// <summary>Quita los montos en lempiras de un texto del historial.</summary>
    public static string? SinMontos(string? texto) =>
        string.IsNullOrEmpty(texto) ? texto : Monto.Replace(texto, "").Trim();
}
