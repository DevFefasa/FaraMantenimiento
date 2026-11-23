namespace FM.OrigenDatos.Modelos.Reportes;

// Callers: ReporteRepositorio.HojaVidaAsync / HojaVidaUbicacionAsync; ReportesController; ExportacionServicio.PdfHojaVida*
// API: sp_reporte_activo_hojavida (147), sp_reporte_ubicacion_hojavida (148)
// Schema: ActivoHojaVida* + UbicacionHojaVidaModelo; costo = presupuestos APROBADO + materiales
// User: "Punto 22: hoja de vida... vista por ubicación... reincidencias... costo acumulado (presupuestos + materiales)."

public class ActivoHojaVidaModelo
{
    public int FiActivoId { get; set; }
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public string? FcMarca { get; set; }
    public string? FcModelo { get; set; }
    public string? FcSerie { get; set; }
    public DateTime? FdFechaInstalacion { get; set; }
    public string FcSucursalNombre { get; set; } = "";
    public string? FcSucursalCodigo { get; set; }
    public string? FcUbicacionNombre { get; set; }
    public string? FcCategoriaNombre { get; set; }
    public string? FcCategoriaCodigo { get; set; }
}

public class ActivoHojaVidaTicketModelo
{
    public int FiTicketId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaIngreso { get; set; }
    public string FcTipoNombre { get; set; } = "";
    public bool FbEsPreventivo { get; set; }
    public string FcCategoriaNombre { get; set; } = "";
    public string FcEstadoNombre { get; set; } = "";
    public string? FcEstadoCodigo { get; set; }
    public string? FcDiagnostico { get; set; }
    public string? FcCausaRaiz { get; set; }
    public bool FbReincidente { get; set; }
    public string? FcActivoCodigo { get; set; }
    public string? FcActivoNombre { get; set; }
    public decimal FnCostoPresupuestos { get; set; }
    public decimal FnCostoMateriales { get; set; }
    public decimal FnCostoTotal { get; set; }
}

public class ActivoHojaVidaTotalesModelo
{
    public int FiTickets { get; set; }
    public int FiCorrectivos { get; set; }
    public int FiPreventivos { get; set; }
    public int FiReincidencias { get; set; }
    public decimal FnCostoPresupuestos { get; set; }
    public decimal FnCostoManoObra { get; set; }
    public decimal FnCostoMateriales { get; set; }
    public decimal FnCostoProveedor { get; set; }
    public decimal FnCostoTotal { get; set; }
    public decimal? FnMtbfDias { get; set; }
    public DateTime? FdUltimaIntervencion { get; set; }
    public int FiDiasReincidencia { get; set; }
}

/// <summary>Cabecera de hoja de vida por ubicación (mig 148).</summary>
public class UbicacionHojaVidaModelo
{
    public int FiUbicacionId { get; set; }
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public int FiSucursalId { get; set; }
    public string? FcSucursalCodigo { get; set; }
    public string FcSucursalNombre { get; set; } = "";
    public string? FcEdificioNombre { get; set; }
    public int FiActivos { get; set; }
}
