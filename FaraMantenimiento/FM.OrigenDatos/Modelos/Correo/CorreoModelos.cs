namespace FM.OrigenDatos.Modelos.Correo;

/// <summary>Fila de sp_correo_pendientes_listar (cuerpo cifrado; se descifra en Programación).</summary>
public class CorreoBandejaModelo
{
    public int FiId { get; set; }
    public string FcPara { get; set; } = "";
    public string FcAsunto { get; set; } = "";
    public string FcCuerpoCifrado { get; set; } = "";
    public string FcTipo { get; set; } = "";
    public string FcFormato { get; set; } = "TEXTO";
    public int? FiTicketId { get; set; }
    public int FiIntentos { get; set; }
    public DateTime FdCreado { get; set; }
}

/// <summary>Datos del ticket para las plantillas (sp_correo_ticket_datos, 2.º result set).</summary>
public class CorreoTicketModelo
{
    public int FiId { get; set; }
    public string FcNumero { get; set; } = "";
    public DateTime FdFechaIngreso { get; set; }
    public string? FcDescripcion { get; set; }
    public string? FcSolicitanteNombre { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcPrioridadNombre { get; set; }
    public string? FcEstadoCodigo { get; set; }
    public string? FcEstadoNombre { get; set; }
    public string? FcTipoNombre { get; set; }
    public bool FbRequiereAprobacion { get; set; } = true;
    public string? FcCategoriaNombre { get; set; }
    public string? FcMotivoEsperaNombre { get; set; }
    public string? FcMotivoRechazoNombre { get; set; } // mig 133
    public string? FcTipoResponsable { get; set; }
    public string? FcResponsableNombre { get; set; }
    public DateTime? FdFechaProgramada { get; set; }
    public DateTime? FdLimiteRespuesta { get; set; }
    public DateTime? FdLimiteSolucion { get; set; }
    public string? FcUltimoComentario { get; set; }
}

/// <summary>
/// Datos de la solicitud de montacargas para las plantillas (sp_correo_montacargas_datos, 2.º result set; mig 158).
/// Callers: CorreoServicio.EncolarMontacargas*Async, PlantillaCorreo.Montacargas*.
/// </summary>
public class CorreoMontacargasModelo
{
    public int FiId { get; set; }
    public string FcNumero { get; set; } = "";
    public string? FcEstadoCodigo { get; set; }
    public string? FcEstadoNombre { get; set; }
    public string? FcEstadoColor { get; set; }
    public string? FcPrioridad { get; set; }
    public string? FcMotivo { get; set; }
    public DateTime FdCreado { get; set; }
    public string? FcMontacargasNombre { get; set; }
    public string? FcMontacargasCodigo { get; set; }
    public string? FcSucursalNombre { get; set; }
    public int FiOperadorId { get; set; }
    public string? FcOperadorNombre { get; set; }
    public int FiRegistroId { get; set; }
    public string? FcRegistroTipo { get; set; }
    public DateTime? FdFechaRegistro { get; set; }
    public string? FcResultado { get; set; }
    public string? FcPuedeOperar { get; set; }
    public string? FcUltimoComentario { get; set; }
    public int? FiUltimoUsuarioId { get; set; }
    public string? FcUltimoUsuarioNombre { get; set; }
    public DateTime? FdUltimoCambio { get; set; }
}

/// <summary>Destinatario por grupo: SOLICITANTE, RESPONSABLE, JEFATURA, MANTENIMIENTO (montacargas: REVISOR, GERENTE, OPERADOR).</summary>
/// Callers: sp_ticket_presupuesto_aprobadores_listar (mig 140 + fiUsuarioId); CorreoServicio.EncolarPresupuestoAprobadoresAsync.
/// User: "ligado al aprobador y al nivel" (tokens de presupuesto desde el correo).
public class CorreoDestinatarioModelo
{
    public string FcGrupo { get; set; } = "";
    public string FcCorreo { get; set; } = "";
    public string? FcNombre { get; set; }
    /// <summary>Usuario del aprobador (mig 140: tokens de presupuesto ligados al usuario).</summary>
    public int? FiUsuarioId { get; set; }
}

/// <summary>Alerta SLA sin correo encolado (sp_correo_sla_alertas_pendientes).</summary>
public class CorreoSlaAlertaModelo
{
    public int FiId { get; set; }
    public int FiTicketId { get; set; }
    public string FcTipo { get; set; } = "";
    public DateTime FdFecha { get; set; }
    public string? FcDetalle { get; set; }
}
