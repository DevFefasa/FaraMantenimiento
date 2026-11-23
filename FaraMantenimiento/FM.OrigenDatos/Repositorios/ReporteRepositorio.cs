using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Reportes;

namespace FM.OrigenDatos.Repositorios;

public class ReporteRepositorio
{
    private readonly IEjecutorSp _sp;

    public ReporteRepositorio(IEjecutorSp sp) => _sp = sp;

    private static object Param(ReporteFiltroModelo f) => new
    {
        p_fdDesde = f.FdDesde,
        p_fdHasta = f.FdHasta,
        p_fiSucursalId = f.FiSucursalId,
        p_fiRegionId = f.FiRegionId,
        p_fiTipoMantenimientoId = f.FiTipoMantenimientoId,
        // User instruction: filtro Área/Departamento en reportes/exportación
        p_fiAreaId = f.FiAreaId,
        p_fiDepartamentoId = f.FiDepartamentoId,
        p_fiCategoriaId = f.FiCategoriaId,
        p_fiPrioridadId = f.FiPrioridadId,
        p_fiEstadoId = f.FiEstadoId,
        p_fiTecnicoId = f.FiTecnicoId,
        p_fiProveedorId = f.FiProveedorId
    };

    public Task<RespuestaSp<ReporteResumenModelo>> ResumenAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarAsync<ReporteResumenModelo>("sp_reporte_resumen", Param(f), ct);

    public Task<RespuestaSp<ReporteTiempoModelo>> TiemposAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarAsync<ReporteTiempoModelo>("sp_reporte_tiempos", Param(f), ct);

    public Task<RespuestaSp<ReporteSlaModelo>> SlaAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarAsync<ReporteSlaModelo>("sp_reporte_sla", Param(f), ct);

    public Task<RespuestaSp<ReporteTipoModelo>> TipoAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarAsync<ReporteTipoModelo>("sp_reporte_tipo", Param(f), ct);

    public Task<(RespuestaSp Cabecera, List<ReporteMtbfModelo> PorActivo, List<ReporteMtbfModelo> PorSucursal)> MtbfAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarDosAsync<ReporteMtbfModelo, ReporteMtbfModelo>("sp_reporte_mtbf", Param(f), ct);

    public Task<(RespuestaSp Cabecera, List<ReporteReincidenciaResumenModelo> Resumen, List<ReporteReincidenciaDetalleModelo> Detalle)> ReincidenciaAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarDosAsync<ReporteReincidenciaResumenModelo, ReporteReincidenciaDetalleModelo>("sp_reporte_reincidencia", Param(f), ct);

    public Task<(RespuestaSp Cabecera, List<ReporteCostoModelo> PorSucursal, List<ReporteCostoModelo> PorCategoria, List<ReporteCostoModelo> PorActivo)> CostosAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarTresAsync<ReporteCostoModelo, ReporteCostoModelo, ReporteCostoModelo>("sp_reporte_costos", Param(f), ct);

    // Mig 134: costos por categoría contable (OPEX / CAPEX).
    public Task<RespuestaSp<ReporteCostoModelo>> CostosContableAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarAsync<ReporteCostoModelo>("sp_reporte_costos_contable", Param(f), ct);

    public Task<(RespuestaSp Cabecera, List<ReporteProductividadModelo> Tecnicos, List<ReporteProductividadModelo> Proveedores)> ProductividadAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarDosAsync<ReporteProductividadModelo, ReporteProductividadModelo>("sp_reporte_productividad", Param(f), ct);

    public Task<(RespuestaSp Cabecera, List<ReporteSatisfaccionResumenModelo> Resumen, List<ReporteSatisfaccionDetalleModelo> Detalle)> SatisfaccionAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarDosAsync<ReporteSatisfaccionResumenModelo, ReporteSatisfaccionDetalleModelo>("sp_reporte_satisfaccion", Param(f), ct);

    // Mig 112: calendario general de tickets (CREADOS o PROGRAMADOS).
    public Task<(RespuestaSp Cabecera, List<TicketCalendarioDiaModelo> Dias, List<TicketCalendarioItemModelo> Tickets)> TicketCalendarioAsync(DateTime desde, DateTime hasta, int? sucursalId, string? baseFecha, CancellationToken ct = default) =>
        _sp.EjecutarDosAsync<TicketCalendarioDiaModelo, TicketCalendarioItemModelo>("sp_ticket_calendario", new { p_fdDesde = desde.Date, p_fdHasta = hasta.Date, p_fiSucursalId = sucursalId, p_fcBase = baseFecha }, ct);

    // Mig 111: tablero de satisfacción (por responsable + comentarios).
    public Task<(RespuestaSp Cabecera, List<ReporteSatisfaccionResponsableModelo> PorResponsable, List<ReporteSatisfaccionComentarioModelo> Comentarios)> SatisfaccionComentariosAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarDosAsync<ReporteSatisfaccionResponsableModelo, ReporteSatisfaccionComentarioModelo>("sp_reporte_satisfaccion_comentarios", Param(f), ct);

    public Task<RespuestaSp<ReporteTendenciaModelo>> TendenciaAsync(ReporteFiltroModelo f, CancellationToken ct = default) =>
        _sp.EjecutarAsync<ReporteTendenciaModelo>("sp_reporte_tendencia", Param(f), ct);

    public Task<(RespuestaSp Cabecera, List<ActivoHojaVidaModelo> Activo, List<ActivoHojaVidaTicketModelo> Tickets, List<ActivoHojaVidaTotalesModelo> Totales)> HojaVidaAsync(int fiActivoId, CancellationToken ct = default) =>
        _sp.EjecutarTresAsync<ActivoHojaVidaModelo, ActivoHojaVidaTicketModelo, ActivoHojaVidaTotalesModelo>(
            "sp_reporte_activo_hojavida", new { p_fiActivoId = fiActivoId }, ct);

    // Callers: ReporteServicio.HojaVidaUbicacionAsync; ReportesController.HojaVida vista=ubicacion; ExportacionServicio.PdfHojaVidaUbicacion
    // API: sp_reporte_ubicacion_hojavida(p_fiUbicacionId). Schema: UbicacionHojaVidaModelo + ActivoHojaVidaTicketModelo + Totales (mig 148)
    // User: "HojaVidaUbicacionAsync → sp_reporte_ubicacion_hojavida"
    public Task<(RespuestaSp Cabecera, List<UbicacionHojaVidaModelo> Ubicacion, List<ActivoHojaVidaTicketModelo> Tickets, List<ActivoHojaVidaTotalesModelo> Totales)> HojaVidaUbicacionAsync(int fiUbicacionId, CancellationToken ct = default) =>
        _sp.EjecutarTresAsync<UbicacionHojaVidaModelo, ActivoHojaVidaTicketModelo, ActivoHojaVidaTotalesModelo>(
            "sp_reporte_ubicacion_hojavida", new { p_fiUbicacionId = fiUbicacionId }, ct);

    // Callers: ReporteServicio.PresupuestoConsumoAsync; ReportesController Index pestana=presupuesto; ArmarTablaAsync
    // API: sp_reporte_presupuesto_consumo(p_fiAnio, p_fiSucursalId, p_fiCategoriaId). Schema: PresupuestoConsumoModelo (mig 145)
    // User: "PresupuestoConsumoAsync(anio, sucursalId?, categoriaId?) → sp_reporte_presupuesto_consumo"
    public Task<RespuestaSp<PresupuestoConsumoModelo>> PresupuestoConsumoAsync(int anio, int? sucursalId = null, int? categoriaId = null, CancellationToken ct = default) =>
        _sp.EjecutarAsync<PresupuestoConsumoModelo>("sp_reporte_presupuesto_consumo",
            new { p_fiAnio = anio, p_fiSucursalId = sucursalId, p_fiCategoriaId = categoriaId }, ct);

    // Callers: ReporteMensualServicio. Schema: sp_reporte_mensual_* p_fdDesde/p_fdHasta. User: "reporte SLA del mes anterior"
    public Task<(RespuestaSp Cabecera, List<ReporteSlaModelo> SlaPrioridad, List<ReporteSlaCategoriaModelo> SlaCategoria, List<ReporteTiempoCerradoModelo> TiemposCerrados)> MensualIndicadoresAsync(
        DateTime desde, DateTime hasta, CancellationToken ct = default) =>
        _sp.EjecutarTresAsync<ReporteSlaModelo, ReporteSlaCategoriaModelo, ReporteTiempoCerradoModelo>(
            "sp_reporte_mensual_indicadores", new { p_fdDesde = desde, p_fdHasta = hasta }, ct);

    public Task<(RespuestaSp Cabecera, List<ReporteAbiertoAntiguoModelo> Abiertos, List<ReporteVencidoModelo> Vencidos, List<ReporteMensualTicketModelo> Tickets)> MensualDetalleAsync(
        DateTime desde, DateTime hasta, CancellationToken ct = default) =>
        _sp.EjecutarTresAsync<ReporteAbiertoAntiguoModelo, ReporteVencidoModelo, ReporteMensualTicketModelo>(
            "sp_reporte_mensual_detalle", new { p_fdDesde = desde, p_fdHasta = hasta }, ct);

    public Task<RespuestaSp> MensualMarcarEnviadoAsync(string periodoYyyyMm, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_reporte_mensual_marcar_enviado", new { p_fcPeriodo = periodoYyyyMm }, ct);

    // Mig 139: Dashboard de tiempos (cerrados, abiertos y duración por etapa).
    public Task<(RespuestaSp Cabecera, List<DashboardTiempoCerradoModelo> Cerrados, List<DashboardTiempoAbiertoModelo> Abiertos, List<DashboardTiempoEtapaModelo> Etapas)> DashboardTiemposAsync(
        ReporteFiltroModelo f, int fiUsuarioId, bool fbVerTodos, CancellationToken ct = default) =>
        _sp.EjecutarTresAsync<DashboardTiempoCerradoModelo, DashboardTiempoAbiertoModelo, DashboardTiempoEtapaModelo>(
            "sp_reporte_dashboard_tiempos",
            new
            {
                p_fdDesde = f.FdDesde,
                p_fdHasta = f.FdHasta,
                p_fiSucursalId = f.FiSucursalId,
                p_fiCategoriaId = f.FiCategoriaId,
                p_fiPrioridadId = f.FiPrioridadId,
                p_fiUsuarioId = fiUsuarioId,
                p_fbVerTodos = fbVerTodos
            }, ct);
}

