namespace FM.OrigenDatos.Modelos.Reportes;

// Callers: ReporteRepositorio.PresupuestoConsumoAsync; ReportesController pestana=presupuesto; ExportacionServicio
// API: sp_reporte_presupuesto_consumo (mig 145)
// Schema: fiAnio/fiMes, fnMontoAprobado, fnConsumo*, fnPctUsado, fcSemaforo
// User: "Reporte: consumo mensual (presupuestos aprobados + materiales de tickets) contra lo aprobado, con % usado y semáforo."

public class PresupuestoConsumoModelo
{
    public int FiPresupuestoAnualId { get; set; }
    public int FiAnio { get; set; }
    public int FiMes { get; set; }
    public string FcPeriodo { get; set; } = "";
    public string FcPeriodoEtiqueta { get; set; } = "";
    public int FiSucursalId { get; set; }
    public string? FcSucursalCodigo { get; set; }
    public string FcSucursalNombre { get; set; } = "";
    public int FiCategoriaId { get; set; }
    public string? FcCategoriaCodigo { get; set; }
    public string FcCategoriaNombre { get; set; } = "";
    public decimal FnMontoAprobado { get; set; }
    public decimal FnConsumoPresupuestos { get; set; }
    public decimal FnConsumoMateriales { get; set; }
    public decimal FnConsumoMes { get; set; }
    public decimal FnConsumoAcumulado { get; set; }
    public decimal? FnPctUsado { get; set; }
    public string FcSemaforo { get; set; } = "GRIS";
}
