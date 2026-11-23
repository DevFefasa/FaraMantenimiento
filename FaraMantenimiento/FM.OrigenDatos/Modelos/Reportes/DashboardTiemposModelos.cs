namespace FM.OrigenDatos.Modelos.Reportes;

/// <summary>Ticket cerrado de sp_reporte_dashboard_tiempos (mig 139).</summary>
public class DashboardTiempoCerradoModelo
{
    public int FiTicketId { get; set; }
    public string FcNumero { get; set; } = "";
    public int? FiCategoriaId { get; set; }
    public string FcCategoriaNombre { get; set; } = "";
    public int? FiCategoriaOrden { get; set; }
    public int? FiPrioridadId { get; set; }
    public string FcPrioridadNombre { get; set; } = "";
    public int? FiPrioridadOrden { get; set; }
    public string? FcPrioridadColor { get; set; }
    public decimal? FnHorasResolucion { get; set; }
    public decimal? FnHorasCierre { get; set; }
}

/// <summary>Ticket abierto de sp_reporte_dashboard_tiempos (mig 139).</summary>
public class DashboardTiempoAbiertoModelo
{
    public int FiTicketId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaIngreso { get; set; }
    public int FiEstadoId { get; set; }
    public string FcEstadoNombre { get; set; } = "";
    public int FiEstadoOrden { get; set; }
    public string? FcEstadoColor { get; set; }
    public int? FiCategoriaId { get; set; }
    public string FcCategoriaNombre { get; set; } = "";
    public int? FiCategoriaOrden { get; set; }
    public int? FiPrioridadId { get; set; }
    public string FcPrioridadNombre { get; set; } = "";
    public int? FiPrioridadOrden { get; set; }
    public string? FcPrioridadColor { get; set; }
    public decimal FnHorasAbierto { get; set; }
}

/// <summary>Duración por etapa del flujo de sp_reporte_dashboard_tiempos (mig 139).</summary>
public class DashboardTiempoEtapaModelo
{
    public int FiOrden { get; set; }
    public string FcEtapa { get; set; } = "";
    public int FiTickets { get; set; }
    public decimal? FnHorasMinimo { get; set; }
    public decimal? FnHorasPromedio { get; set; }
    public decimal? FnHorasMaximo { get; set; }
}
