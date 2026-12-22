using FM.OrigenDatos.Conexion;

namespace FM.OrigenDatos.Modelos.Tickets;

public class TicketListaModelo
{
    public int FiId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaIngreso { get; set; }
    public int? FiSolicitanteId { get; set; }
    public string FcSolicitanteNombre { get; set; } = "";
    public int FiSucursalId { get; set; }
    public string? FcSucursalNombre { get; set; }
    public int FiTipoMantenimientoId { get; set; }
    public string? FcTipoNombre { get; set; }
    public int? FiCategoriaId { get; set; }
    public string? FcCategoriaNombre { get; set; }
    public int? FiPrioridadId { get; set; }
    public string? FcPrioridadNombre { get; set; }
    public string? FcPrioridadCodigo { get; set; }
    public string? FcPrioridadColor { get; set; }
    /// <summary>Días desde la creación hasta hoy (null si el ticket ya está cerrado).</summary>
    public int? FiDiasAbierto { get; set; }
    public int FiEstadoId { get; set; }
    public string? FcEstadoCodigo { get; set; }
    public string? FcEstadoNombre { get; set; }
    public string? FcEstadoColor { get; set; }
    public bool FbFinal { get; set; }
    public string? FcTipoResponsable { get; set; }
    public int? FiTecnicoId { get; set; }
    public string? FcTecnicoNombre { get; set; }
    public int? FiProveedorId { get; set; }
    // Callers: sp_ticket_obtener / Detalle. Schema: ticket.fcProveedorSap* (mig 91).
    // User: "se guarda código + nombre" del proveedor SAP
    public string? FcProveedorSapCodigo { get; set; }
    public string? FcProveedorSapNombre { get; set; }
    public string? FcProveedorNombre { get; set; }
    public bool FbReincidencia { get; set; }
    public DateTime? FdLimiteRespuesta { get; set; }
    public DateTime? FdLimiteSolucion { get; set; }
    // Mig 109: fecha de resuelto/cierre para la bandeja.
    public DateTime? FdResuelto { get; set; }
    public DateTime? FdCerrado { get; set; }
    public bool? FbSlaRespuestaCumplido { get; set; }
    public bool? FbSlaSolucionCumplido { get; set; }
    public string? FcDescripcionCorta { get; set; }
    public string FcSemaforoSla { get; set; } = "VERDE";
}

public class TicketDetalleModelo : TicketListaModelo
{
    public string? FcCargo { get; set; }
    public string? FcCorreo { get; set; }
    public string? FcTelefono { get; set; }
    public string? FcSucursalCodigo { get; set; }
    public int? FiAreaId { get; set; }
    public string? FcAreaNombre { get; set; }
    public int? FiDepartamentoId { get; set; }
    public string? FcDepartamentoNombre { get; set; }
    public int? FiUbicacionId { get; set; }
    public string? FcUbicacionNombre { get; set; }
    public string? FcUbicacionDetalle { get; set; }
    public int? FiActivoId { get; set; }
    public string? FcActivoNombre { get; set; }
    public string? FcActivoCodigo { get; set; }
    // Mig 170
    public int? FiElementoId { get; set; }
    public string? FcElementoNombre { get; set; }
    public string? FcTipoCodigo { get; set; }
    public bool FbRequiereAprobacion { get; set; }
    public bool FbEsPreventivo { get; set; }
    public bool FbEsPostFalla { get; set; }
    public bool FbRequiereFechaSugerida { get; set; }
    public string? FcCategoriaCodigo { get; set; }
    public int? FiHorasRespuesta { get; set; } // NULL sin prioridad (mig 122/125)
    public int? FiHorasSolucion { get; set; }
    public string FcDescripcion { get; set; } = "";
    public DateTime? FdFechaSugerida { get; set; }
    public int? FiMotivoEsperaId { get; set; }
    public string? FcMotivoEsperaNombre { get; set; }
    public int? FiMotivoRechazoId { get; set; } // mig 133
    public string? FcMotivoRechazoNombre { get; set; }
    public int? FiCategoriaContableId { get; set; } // mig 133: OPEX / CAPEX
    public string? FcCategoriaContableNombre { get; set; }
    public DateTime? FdFechaProgramada { get; set; }
    public DateTime? FdFechaInicio { get; set; }
    public DateTime? FdFechaFin { get; set; }
    public decimal? FnHorasTrabajadas { get; set; }
    public decimal? FnCostoManoObra { get; set; }
    public decimal? FnCostoMateriales { get; set; }
    public decimal? FnCostoProveedor { get; set; }
    /// <summary>Envío de lista de materiales a Compras (mig 141). Callers: Detalle.cshtml.</summary>
    public DateTime? FdEnvioCompras { get; set; }
    /// <summary>Fecha en que se subió la orden de compra/venta (mig 141).</summary>
    public DateTime? FdOrdenCompra { get; set; }
    /// <summary>Minutos entre envío a compras y orden subida (NULL si falta alguna fecha).</summary>
    public int? FiMinutosCompras { get; set; }
    public string? FcDiagnostico { get; set; }
    public string? FcCausaRaiz { get; set; }
    public string? FcTrabajoRealizado { get; set; }
    public string? FcAccionesPreventivas { get; set; }
    public int? FiTicketReincidenteId { get; set; }
    public string? FcTicketReincidenteNumero { get; set; }
    public DateTime? FdPrimeraRespuesta { get; set; }
    public DateTime? FdValidado { get; set; }
    public DateTime? FdInicioEspera { get; set; }
    public int FiMinutosEnEspera { get; set; }
    public bool FbCierreAutomatico { get; set; }
}

public class TicketEstadoHistorialModelo
{
    public int FiId { get; set; }
    public int FiTicketId { get; set; }
    public int? FiEstadoAnteriorId { get; set; }
    public string? FcEstadoAnteriorCodigo { get; set; }
    public string? FcEstadoAnteriorNombre { get; set; }
    public int FiEstadoId { get; set; }
    public string? FcEstadoCodigo { get; set; }
    public string? FcEstadoNombre { get; set; }
    public string? FcEstadoColor { get; set; }
    public int? FiMotivoEsperaId { get; set; }
    public string? FcMotivoEsperaNombre { get; set; }
    public int? FiMotivoRechazoId { get; set; } // mig 133
    public string? FcMotivoRechazoNombre { get; set; }
    public string? FcComentario { get; set; }
    public int? FiUsuarioId { get; set; }
    public string? FcUsuarioNombre { get; set; }
    public DateTime FdFecha { get; set; }
}

/// <summary>Próximo trabajo programado (sp_ticket_programados_listar, mig 133).</summary>
public class TicketProgramadoModelo
{
    public int FiId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaProgramada { get; set; }
    public int FiSucursalId { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcUbicacionNombre { get; set; }
    public string? FcDescripcion { get; set; }
    public string? FcEstadoCodigo { get; set; }
    public string? FcEstadoNombre { get; set; }
    public string? FcEstadoColor { get; set; }
    public string? FcResponsableNombre { get; set; }
    public bool FbEsMio { get; set; }
}

public class TicketMaterialModelo
{
    public int FiId { get; set; }
    public int FiTicketId { get; set; }
    public string? FcCodigoSap { get; set; }
    public string? FcBodega { get; set; }
    public string FcDescripcion { get; set; } = "";
    public decimal FnCantidad { get; set; }
    public string? FcUnidad { get; set; }
    public decimal FnCostoUnitario { get; set; }
    public decimal FnTotal { get; set; }
    public DateTime FdCreado { get; set; }
    public int? FiCreadoPor { get; set; }
}

/// <summary>Bloqueo del envío a Compras y cómo va el último correo (mig 162).</summary>
public class TicketComprasEstadoModelo
{
    public bool FbReenvioCompras { get; set; }
    public string? FcPara { get; set; }
    public bool? FbEnviado { get; set; }
    public DateTime? FdEnviado { get; set; }
    public int? FiIntentos { get; set; }
    public string? FcError { get; set; }
}

public class TicketEncuestaModelo
{
    public int FiId { get; set; }
    public int FiTicketId { get; set; }
    public byte FiCalificacion { get; set; }
    public bool FbConforme { get; set; }
    public string? FcComentario { get; set; }
    /// <summary>Conforme por cierre automático (sin respuesta). Mig 132.</summary>
    public bool FbAutomatica { get; set; }
    public DateTime FdFecha { get; set; }
    public int? FiUsuarioId { get; set; }
}

public class TicketComentarioModelo
{
    public int FiId { get; set; }
    public int FiTicketId { get; set; }
    public string FcComentario { get; set; } = "";
    public bool FbInterno { get; set; }
    public int? FiUsuarioId { get; set; }
    public string? FcUsuarioNombre { get; set; }
    public DateTime FdFecha { get; set; }
}

public class TicketObtenerResultado
{
    public RespuestaSp Cabecera { get; set; } = new();
    public TicketDetalleModelo? Ticket { get; set; }
    public List<TicketEstadoHistorialModelo> Historial { get; set; } = new();
    public List<TicketMaterialModelo> Materiales { get; set; } = new();
    public TicketEncuestaModelo? Encuesta { get; set; }
    public List<TicketComentarioModelo> Comentarios { get; set; } = new();
    public List<TicketPresupuestoModelo> Presupuestos { get; set; } = new();
    public List<TicketPresupuestoPasoModelo> PresupuestoPasos { get; set; } = new();
    public List<PresupuestoNivelModelo> PresupuestoNiveles { get; set; } = new();
}

/// <summary>Paso de la aprobación escalonada del presupuesto (mig 118): ENVIADO, APROBADO, RECHAZADO, ESCALADO.</summary>
public class TicketPresupuestoPasoModelo
{
    public int FiId { get; set; }
    public int FiPresupuestoId { get; set; }
    public int? FiNivel { get; set; }
    public string? FcNivelNombre { get; set; }
    public decimal FnMonto { get; set; }
    public string FcAccion { get; set; } = "";
    public string? FcComentario { get; set; }
    public int? FiUsuarioId { get; set; }
    public string? FcUsuarioNombre { get; set; }
    public DateTime FdFecha { get; set; }
}

/// <summary>Nivel de aprobación de presupuestos configurado (mig 118). FnMontoLimite NULL = sin límite definido.</summary>
public class PresupuestoNivelModelo
{
    public int FiNivel { get; set; }
    public string FcNombre { get; set; } = "";
    public int? FiRolId { get; set; }
    public string? FcRolCodigo { get; set; }
    public int? FiUsuarioId { get; set; }
    public string? FcUsuarioNombre { get; set; }
    public decimal? FnMontoLimite { get; set; }
    public bool FbUltimo { get; set; }
}

/// <summary>Token de un solo uso para aprobar/rechazar presupuesto desde el correo (mig 140).</summary>
public class PresupuestoTokenModelo
{
    public int FiId { get; set; }
    public int FiPresupuestoId { get; set; }
    public int FiTicketId { get; set; }
    public int FiNivel { get; set; }
    public int FiUsuarioId { get; set; }
    public string FcToken { get; set; } = "";
    public string FcAccion { get; set; } = "";
    public DateTime FdVence { get; set; }
    public bool FbUsado { get; set; }
    public DateTime? FdUsado { get; set; }
    public DateTime FdCreado { get; set; }
    public bool FbInvalido { get; set; }
    /// <summary>OK, USADO, VENCIDO, DECIDIDO, NIVEL.</summary>
    public string FcEstadoToken { get; set; } = "";
    public string? FcTicketNumero { get; set; }
    public decimal FnMonto { get; set; }
    public string? FcPresupuestoDescripcion { get; set; }
    public string? FcPresupuestoEstado { get; set; }
    public int? FiNivelActual { get; set; }
    public string? FcNivelNombre { get; set; }
    public string? FcAprobadorNombre { get; set; }
    public string? FcProveedorNombre { get; set; }
}

/// <summary>Presupuesto del proveedor externo con la decisión de jefatura (mig 117).</summary>
public class TicketPresupuestoModelo
{
    public int FiId { get; set; }
    public int FiTicketId { get; set; }
    public string? FcProveedorCodigo { get; set; }
    public string? FcProveedorNombre { get; set; }
    public decimal FnMonto { get; set; }
    public string? FcDescripcion { get; set; }
    public int? FiAdjuntoId { get; set; }
    public string? FcAdjuntoNombre { get; set; }
    public string FcEstado { get; set; } = "";
    public string? FcComentarioDecision { get; set; }
    public DateTime? FdDecision { get; set; }
    public string? FcDecididoPorNombre { get; set; }
    public DateTime FdCreado { get; set; }
    public string? FcCreadoPorNombre { get; set; }
    public int? FiNivelActual { get; set; }
    public string? FcNivelActualNombre { get; set; }
}
