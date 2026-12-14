namespace FM.Programacion.Servicios.Tickets;

public class TicketFiltro
{
    public int? FiSolicitanteId { get; set; }
    public int? FiEstadoId { get; set; }
    public string? FcEstadoCodigo { get; set; }
    public int? FiSucursalId { get; set; }
    public int? FiPrioridadId { get; set; }
    public int? FiTipoMantenimientoId { get; set; }
    public int? FiCategoriaId { get; set; }
    public string? FcTipoResponsable { get; set; }
    public int? FiTecnicoId { get; set; }
    public int? FiProveedorId { get; set; }
    public DateTime? FdDesde { get; set; }
    public DateTime? FdHasta { get; set; }
    public string? FcTexto { get; set; }
    public bool FbSoloAbiertos { get; set; }
    public int FiPagina { get; set; } = 1;
    public int FiTamano { get; set; } = 20;
}

public class TicketAccionesDisponibles
{
    public bool PuedeEvaluar { get; set; }
    public bool PuedeAprobar { get; set; }
    public bool PuedeRechazar { get; set; }
    public bool PuedeAsignar { get; set; }
    public bool PuedeCambiarPrioridad { get; set; }
    public bool PuedeIniciar { get; set; }
    public bool PuedePonerEspera { get; set; }
    public bool PuedeSalirEspera { get; set; }
    public bool PuedeResolver { get; set; }
    public bool PuedeEjecucion { get; set; }
    public bool PuedeMateriales { get; set; }
    public bool PuedeComentar { get; set; }
    public bool PuedeEncuesta { get; set; }
    public bool PuedeCerrar { get; set; }
    public bool PuedeAdjuntos { get; set; }
    /// <summary>Mig 167: el solicitante borra (lógico) su ticket mientras está en RECIBIDO.</summary>
    public bool PuedeEliminar { get; set; }

    // Presupuesto del proveedor externo (mig 117).
    public bool PresupuestoRequerido { get; set; }
    public bool FaltaPresupuestoAprobado { get; set; }
    public bool PuedePresupuesto { get; set; }
    public bool PuedeDecidirPresupuesto { get; set; }
    public int? PresupuestoPendienteId { get; set; }
    public decimal? PresupuestoAprobadoMonto { get; set; }

    // Aprobación escalonada (mig 118): el aprobador del nivel actual aprueba dentro de su límite, rechaza o escala.
    public string? PresupuestoNivelActualNombre { get; set; }
    public decimal? PresupuestoLimiteNivel { get; set; }
    public bool PuedeAprobarPresupuesto { get; set; }
    public bool PresupuestoExcedeLimite { get; set; }
    public bool PuedeEscalarPresupuesto { get; set; }
    public string? PresupuestoSiguienteNivelNombre { get; set; }
    public bool PresupuestoDecideComoAdmin { get; set; }

    // Materiales → Compras (mig 141). Callers: TicketServicio.CalcularAcciones; Views/Tickets/Detalle.
    // User: "Botón en el ticket Enviar a compras" / "Compras sube la orden de venta".
    public bool PuedeEnviarCompras { get; set; }
    /// <summary>Ya se envió a Compras y no hay reenvío autorizado (mig 162): el botón sale bloqueado.</summary>
    public bool ComprasBloqueado { get; set; }
    public bool PuedeAutorizarReenvioCompras { get; set; }
    public FM.OrigenDatos.Modelos.Tickets.TicketComprasEstadoModelo? ComprasEstado { get; set; }
    public bool PuedeSubirOrdenCompra { get; set; }
}
