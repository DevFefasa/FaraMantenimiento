using FaraMantenimiento.Helpers;
using FaraMantenimiento.Models;
using FM.Programacion.Constantes;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using System.Text.Json;

namespace FaraMantenimiento.Controllers;

// El permiso va por acción: Tiempos usa su propia pantalla (DASHBOARD_TIEMPOS).
[Authorize]
public class DashboardController : Controller
{
    private readonly ReporteServicio _reportes;
    private readonly CatalogoServicio _catalogos;
    private readonly TiempoServicio _tiempos;

    public DashboardController(ReporteServicio reportes, CatalogoServicio catalogos, TiempoServicio tiempos)
    {
        _reportes = reportes;
        _catalogos = catalogos;
        _tiempos = tiempos;
    }

    /// <summary>Dashboard de tiempos: cerrados, abiertos y duración por etapa (mig 139).</summary>
    [HttpGet]
    [RequierePermiso(Pantallas.DashboardTiempos)]
    public async Task<IActionResult> Tiempos(ReporteFiltroViewModel filtro, CancellationToken ct)
    {
        ViewData["Title"] = "Dashboard de tiempos";
        ViewData["SinTarjeta"] = true;
        filtro.FdDesde ??= DateTime.Today.AddMonths(-3);
        filtro.FdHasta ??= DateTime.Today;

        var resultado = await _tiempos.ObtenerDashboardAsync(filtro.AFiltro(), AppAccess.UsuarioId(User) ?? 0, ct);
        if (!resultado.Cabecera.FbSucces) TempData["Error"] = resultado.Cabecera.FcMensaje;

        var combos = await _catalogos.ObtenerCombosAsync(ct);
        ViewBag.Filtro = filtro;
        ViewBag.Combos = _catalogos.ACombosReporte(combos.Combos);
        return View(resultado);
    }

    [HttpGet]
    [RequierePermiso(Pantallas.Dashboard)]
    public async Task<IActionResult> Index(ReporteFiltroViewModel filtro, CancellationToken ct)
    {
        ViewData["Title"] = "Dashboard";
        ViewData["SinTarjeta"] = true;
        filtro.FdDesde ??= DateTime.Today.AddMonths(-3);
        filtro.FdHasta ??= DateTime.Today;

        var f = filtro.AFiltro();
        var resumen = await _reportes.ResumenAsync(f, ct);
        var tendencia = await _reportes.TendenciaAsync(f, ct);
        var sla = await _reportes.SlaAsync(f, ct);
        var tipo = await _reportes.TipoAsync(f, ct);
        // Unificado a ObtenerCombosAsync (etapa 4); adapta a modelo legacy de Views/Reportes.
        var combos = await _catalogos.ObtenerCombosAsync(ct);

        ViewBag.Filtro = filtro;
        ViewBag.Combos = _catalogos.ACombosReporte(combos.Combos);
        ViewBag.Resumen = resumen.Datos.FirstOrDefault();
        ViewBag.TendenciaJson = JsonSerializer.Serialize(tendencia.Datos.Select(x => new
        {
            periodo = x.FcPeriodoEtiqueta,
            recibidos = x.FiRecibidos,
            cerrados = x.FiCerrados,
            mttr = x.FnMttrHoras
        }));
        ViewBag.SlaJson = JsonSerializer.Serialize(sla.Datos.Select(x => new
        {
            nombre = x.FcPrioridadNombre,
            pct = x.FnPctSlaSolucion ?? 0
        }));
        ViewBag.TipoJson = JsonSerializer.Serialize(tipo.Datos.Select(x => new
        {
            nombre = x.FcTipoNombre,
            tickets = x.FiTickets,
            preventivo = x.FbEsPreventivo
        }));

        if (!resumen.FbSucces) TempData["Error"] = resumen.FcMensaje;
        return View();
    }

    /// <summary>
    /// Calendario general: cantidad de tickets por día (todos, no solo preventivos). Mig 112.
    /// Reunión 2026-11-16: "un calendario para que vea la cantidad de tickets que caen por día".
    /// </summary>
    [HttpGet]
    [RequierePermiso(Pantallas.Dashboard)]
    public async Task<IActionResult> Calendario(int? anio, int? mes, int? sucursalId, string? @base, CancellationToken ct)
    {
        var hoy = DateTime.Today;
        var y = anio ?? hoy.Year;
        var m = mes ?? hoy.Month;
        if (m < 1) { m = 12; y--; }
        if (m > 12) { m = 1; y++; }
        var desde = new DateTime(y, m, 1);
        var hasta = desde.AddMonths(1).AddDays(-1);
        var baseFecha = string.Equals(@base, "PROGRAMADOS", StringComparison.OrdinalIgnoreCase) ? "PROGRAMADOS" : "CREADOS";

        ViewData["Title"] = "Calendario de tickets";
        var (cab, dias, tickets) = await _reportes.TicketCalendarioAsync(desde, hasta, sucursalId, baseFecha, ct);
        if (!cab.FbSucces) TempData["Error"] = cab.FcMensaje;
        var combos = await _catalogos.ObtenerCombosAsync(ct);

        ViewBag.Anio = y;
        ViewBag.Mes = m;
        ViewBag.Desde = desde;
        ViewBag.Hasta = hasta;
        ViewBag.SucursalId = sucursalId;
        ViewBag.Base = baseFecha;
        ViewBag.Sucursales = combos.Combos.Sucursales;
        ViewBag.Dias = dias;
        ViewBag.Tickets = tickets;
        return View();
    }
}
