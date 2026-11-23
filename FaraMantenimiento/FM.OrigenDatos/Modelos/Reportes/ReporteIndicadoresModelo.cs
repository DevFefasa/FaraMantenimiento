namespace FM.OrigenDatos.Modelos.Reportes;

public class ReporteResumenModelo
{
    public int FiRecibidos { get; set; }
    public int FiAbiertos { get; set; }
    public int FiCerrados { get; set; }
    public int FiBacklog { get; set; }
    public int FiReincidentes { get; set; }
    public decimal? FnHorasRespuestaPromedio { get; set; }
    public decimal? FnHorasSolucionPromedio { get; set; }
    public decimal? FnPctSlaSolucion { get; set; }
    public decimal? FnSatisfaccionPromedio { get; set; }
}

public class ReporteTiempoModelo
{
    public string FcPrioridadCodigo { get; set; } = "";
    public string FcPrioridadNombre { get; set; } = "";
    public int FiTickets { get; set; }
    public decimal? FnHorasRespuestaPromedio { get; set; }
    public decimal? FnHorasSolucionPromedio { get; set; }
    public decimal? FnMttrHoras { get; set; }
}

public class ReporteSlaModelo
{
    public string FcPrioridadCodigo { get; set; } = "";
    public string FcPrioridadNombre { get; set; } = "";
    public int FiTickets { get; set; }
    public int FiSlaRespuestaOk { get; set; }
    public int FiSlaRespuestaNo { get; set; }
    public decimal? FnPctSlaRespuesta { get; set; }
    public int FiSlaSolucionOk { get; set; }
    public int FiSlaSolucionNo { get; set; }
    public decimal? FnPctSlaSolucion { get; set; }
}

public class ReporteTipoModelo
{
    public string FcTipoCodigo { get; set; } = "";
    public string FcTipoNombre { get; set; } = "";
    public bool FbEsPreventivo { get; set; }
    public int FiTickets { get; set; }
    public decimal? FnPorcentaje { get; set; }
}

public class ReporteMtbfModelo
{
    public int? FiActivoId { get; set; }
    public string FcAgrupacion { get; set; } = "";
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public string? FcSucursalNombre { get; set; }
    public int FiFallos { get; set; }
    public decimal? FnMtbfHoras { get; set; }
}

public class ReporteReincidenciaResumenModelo
{
    public int FiTickets { get; set; }
    public int FiReincidentes { get; set; }
    public decimal? FnTasaReincidencia { get; set; }
}

public class ReporteReincidenciaDetalleModelo
{
    public string FcActivoCodigo { get; set; } = "";
    public string FcActivoNombre { get; set; } = "";
    public string FcCategoriaNombre { get; set; } = "";
    public string FcSucursalNombre { get; set; } = "";
    public int FiTickets { get; set; }
    public int FiReincidentes { get; set; }
}

public class ReporteCostoModelo
{
    public int? FiActivoId { get; set; }
    public string FcAgrupacion { get; set; } = "";
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public int FiTickets { get; set; }
    public decimal FnCostoManoObra { get; set; }
    public decimal FnCostoMateriales { get; set; }
    public decimal FnCostoProveedor { get; set; }
    public decimal FnCostoTotal { get; set; }
}

public class ReporteProductividadModelo
{
    public string FcTipoResponsable { get; set; } = "";
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public int FiTickets { get; set; }
    public decimal FnHorasTrabajadas { get; set; }
    public decimal? FnHorasSolucionPromedio { get; set; }
}

public class ReporteSatisfaccionResumenModelo
{
    public int FiEncuestas { get; set; }
    public decimal? FnCalificacionPromedio { get; set; }
    public int FiConformes { get; set; }
    public decimal? FnPctConformes { get; set; }
}

public class ReporteSatisfaccionDetalleModelo
{
    public int FiCalificacion { get; set; }
    public int FiCantidad { get; set; }
    public decimal? FnPorcentaje { get; set; }
}

public class ReporteSatisfaccionResponsableModelo
{
    public string FcResponsable { get; set; } = "";
    public string FcTipoResponsable { get; set; } = "";
    public int FiEncuestas { get; set; }
    public decimal? FnCalificacionPromedio { get; set; }
    public decimal? FnPctConformes { get; set; }
}

public class ReporteSatisfaccionComentarioModelo
{
    public int FiTicketId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFecha { get; set; }
    public int FiCiclo { get; set; }
    public int FiCalificacion { get; set; }
    public bool FbConforme { get; set; }
    /// <summary>Conforme automática (cierre por plazo). Mig 132.</summary>
    public bool FbAutomatica { get; set; }
    public string? FcComentario { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcSolicitanteNombre { get; set; }
    public string? FcResponsable { get; set; }
}

// Mig 112: calendario general de tickets.
public class TicketCalendarioDiaModelo
{
    public DateTime FdDia { get; set; }
    public int FiTotal { get; set; }
    public int FiAbiertos { get; set; }
    public int FiFinalizados { get; set; }
    public int FiUrgentes { get; set; }
}

public class TicketCalendarioItemModelo
{
    public int FiId { get; set; }
    public DateTime FdDia { get; set; }
    public string FcNumero { get; set; } = "";
    public string? FcDescripcionCorta { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcEstadoNombre { get; set; }
    public string? FcEstadoColor { get; set; }
    public bool FbFinal { get; set; }
    public string? FcPrioridadNombre { get; set; }
    public string? FcPrioridadCodigo { get; set; }
    public string? FcTipoNombre { get; set; }
}

public class ReporteTendenciaModelo
{
    public string FcPeriodo { get; set; } = "";
    public string FcPeriodoEtiqueta { get; set; } = "";
    public int FiRecibidos { get; set; }
    public int FiCerrados { get; set; }
    public int FiAbiertos { get; set; }
    public decimal? FnMttrHoras { get; set; }
}

// Callers: ReporteRepositorio.Mensual*; ReporteMensualServicio; PlantillaCorreo.ReporteMensual; ExportacionServicio
// Schema: sp_reporte_mensual_* (fdFechaIngreso/fdCerrado yyyy-MM-dd); no file I/O aquí
// User: "cumplimiento por prioridad y categoria, tickets cerrados con tiempos min/prom/max, abiertos mas antiguos, vencidos"
public class ReporteSlaCategoriaModelo
{
    public string FcCategoriaCodigo { get; set; } = "";
    public string FcCategoriaNombre { get; set; } = "";
    public int FiTickets { get; set; }
    public int FiSlaRespuestaOk { get; set; }
    public int FiSlaRespuestaNo { get; set; }
    public decimal? FnPctSlaRespuesta { get; set; }
    public int FiSlaSolucionOk { get; set; }
    public int FiSlaSolucionNo { get; set; }
    public decimal? FnPctSlaSolucion { get; set; }
}

public class ReporteTiempoCerradoModelo
{
    public string FcPrioridadCodigo { get; set; } = "";
    public string FcPrioridadNombre { get; set; } = "";
    public int FiTickets { get; set; }
    public decimal? FnHorasMin { get; set; }
    public decimal? FnHorasPromedio { get; set; }
    public decimal? FnHorasMax { get; set; }
}

public class ReporteAbiertoAntiguoModelo
{
    public int FiTicketId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaIngreso { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcPrioridadNombre { get; set; }
    public string? FcEstadoNombre { get; set; }
    public int FiDiasAbierto { get; set; }
    public string? FcSolicitanteNombre { get; set; }
}

public class ReporteVencidoModelo
{
    public int FiTicketId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaIngreso { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcPrioridadNombre { get; set; }
    public string? FcEstadoNombre { get; set; }
    public DateTime? FdLimiteRespuesta { get; set; }
    public DateTime? FdLimiteSolucion { get; set; }
    public string FcTipoVencimiento { get; set; } = "";
    public string? FcSolicitanteNombre { get; set; }
}

public class ReporteMensualTicketModelo
{
    public int FiTicketId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaIngreso { get; set; }
    // Mig 146: fechas por etapa para Excel del correo mensual
    public DateTime? FdCreacion { get; set; }
    public DateTime? FdEvaluacion { get; set; }
    public DateTime? FdAprobacion { get; set; }
    public DateTime? FdAsignacion { get; set; }
    public DateTime? FdInicio { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcCategoriaNombre { get; set; }
    public string? FcPrioridadNombre { get; set; }
    public string? FcCategoriaContableNombre { get; set; }
    public string? FcEstadoCodigo { get; set; }
    public string? FcEstadoNombre { get; set; }
    public string? FcSolicitanteNombre { get; set; }
    public string? FcResponsableNombre { get; set; }
    public DateTime? FdFechaSugerida { get; set; }
    public DateTime? FdFechaProgramada { get; set; }
    public DateTime? FdPrimeraRespuesta { get; set; }
    public DateTime? FdFechaInicio { get; set; }
    public DateTime? FdFechaFin { get; set; }
    public DateTime? FdResuelto { get; set; }
    public DateTime? FdValidado { get; set; }
    public DateTime? FdCerrado { get; set; }
    public DateTime? FdLimiteRespuesta { get; set; }
    public DateTime? FdLimiteSolucion { get; set; }
    public bool? FbSlaRespuestaCumplido { get; set; }
    public bool? FbSlaSolucionCumplido { get; set; }
    public decimal FnCostoPresupuestos { get; set; }
    public decimal FnCostoMateriales { get; set; }
    public decimal FnCostoTotal { get; set; }
}

