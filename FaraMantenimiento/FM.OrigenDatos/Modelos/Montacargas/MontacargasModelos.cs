using FM.OrigenDatos.Conexion;

namespace FM.OrigenDatos.Modelos.Montacargas;

// Callers: MontacargasRepositorio / MontacargasServicio / Views/Montacargas. Schema: mig 106-107.

public class MontacargasModelo
{
    public int FiId { get; set; }
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public int FiSucursalId { get; set; }
    public string? FcSucursalNombre { get; set; }
    public int? FiUbicacionId { get; set; }
    public string? FcUbicacionNombre { get; set; }
    public int? FiActivoId { get; set; }
    public string? FcActivoCodigo { get; set; }
    public string? FcMarca { get; set; }
    public string? FcModelo { get; set; }
    public string? FcBodega { get; set; }
    public string? FcCombustible { get; set; }
    public decimal FnHorometro { get; set; }
    public bool FbActivo { get; set; }
    public DateTime? FdUltimaInspeccion { get; set; }
    public bool FbInspeccionHoy { get; set; }
}

public class MontacargasOpcionModelo
{
    public int FiId { get; set; }
    public string FcGrupo { get; set; } = "";
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public string FcRespuesta { get; set; } = "BUENO_MALO";
    public int FiOrden { get; set; }
    public bool FbObligatorio { get; set; }
}

public class MontacargasRegistroListaModelo
{
    public int FiId { get; set; }
    public DateTime FdFecha { get; set; }
    public string FcTipo { get; set; } = "";
    public string FcTurno { get; set; } = "";
    public decimal FnHorometro { get; set; }
    public int FiMontacargasId { get; set; }
    public string? FcMontacargasCodigo { get; set; }
    public string? FcMontacargasNombre { get; set; }
    public int FiSucursalId { get; set; }
    public string? FcSucursalNombre { get; set; }
    public int FiUsuarioId { get; set; }
    public string? FcUsuarioNombre { get; set; }
    public string? FcResultado { get; set; }
    public string? FcPuedeOperar { get; set; }
    public bool? FbCondicionInsegura { get; set; }
    public decimal? FnLibrasGas { get; set; }
    public string? FcCondicionNombre { get; set; }
    public string? FcSucursalDestinoNombre { get; set; }
    public int? FiTicketId { get; set; }
    public string? FcTicketNumero { get; set; }
    public int FiMalos { get; set; }
    // Mig 155: solicitud del registro (null si el registro no reportó falla).
    public int? FiSolicitudId { get; set; }
    public string? FcSolicitudNumero { get; set; }
    public string? FcSolicitudEstado { get; set; }
    public string? FcSolicitudColor { get; set; }
}

public class MontacargasRegistroModelo : MontacargasRegistroListaModelo
{
    public int? FiUbicacionId { get; set; }
    public string? FcUbicacionNombre { get; set; }
    public bool? FbAnomalia { get; set; }
    public string? FcDescripcionFalla { get; set; }
    public string? FcDetalleRuido { get; set; }
    public int? FiMotivoTrasladoId { get; set; }
    public string? FcMotivoTrasladoNombre { get; set; }
    public int? FiSucursalOrigenId { get; set; }
    public string? FcSucursalOrigenNombre { get; set; }
    public string? FcAreaOrigen { get; set; }
    public int? FiSucursalDestinoId { get; set; }
    public string? FcAreaDestino { get; set; }
    public string? FcResponsable { get; set; }
    public int? FiCondicionId { get; set; }
    public string? FcCondicionCodigo { get; set; }
    public string? FcAutoriza { get; set; }
    public string? FcObservaciones { get; set; }
}

public class MontacargasRegistroDetalleModelo
{
    public int FiOpcionId { get; set; }
    public string FcGrupo { get; set; } = "";
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public string FcRespuesta { get; set; } = "BUENO_MALO";
    public int FiOrden { get; set; }
    public string FcValor { get; set; } = "";
}

public class MontacargasRegistroObtenerResultado
{
    public RespuestaSp Cabecera { get; set; } = new();
    public MontacargasRegistroModelo? Registro { get; set; }
    public List<MontacargasRegistroDetalleModelo> Detalle { get; set; } = new();
}

// ================= Solicitudes del módulo (mig 155) =================

/// <summary>Estado del flujo de una solicitud (tabla montacargasestado).</summary>
public class MontacargasEstadoModelo
{
    public int FiId { get; set; }
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public string FcColor { get; set; } = "#6c757d";
    public int FiOrden { get; set; }
    public bool FbFinal { get; set; }
}

/// <summary>Solicitud (cabecera + datos del registro, equipo y estado) devuelta por sp_montacargas_solicitud_listar/obtener.</summary>
public class MontacargasSolicitudModelo
{
    public int FiId { get; set; }
    public string FcNumero { get; set; } = "";
    public int FiRegistroId { get; set; }
    public int FiMontacargasId { get; set; }
    public string? FcMontacargasCodigo { get; set; }
    public string? FcMontacargasNombre { get; set; }
    public int FiSucursalId { get; set; }
    public string? FcSucursalNombre { get; set; }
    public string? FcTipo { get; set; }
    public DateTime FdFechaRegistro { get; set; }
    public int FiOperadorId { get; set; }
    public string? FcOperadorNombre { get; set; }
    public string FcPrioridad { get; set; } = "";
    public string FcMotivo { get; set; } = "";
    public int FiEstadoId { get; set; }
    public string FcEstadoCodigo { get; set; } = "";
    public string FcEstadoNombre { get; set; } = "";
    public string FcEstadoColor { get; set; } = "#6c757d";
    public bool FbEstadoFinal { get; set; }
    public DateTime FdCreado { get; set; }
    /// <summary>Quien creó la solicitud (mig 157); sirve para saber si es "propia" y ocultar Aprobar.</summary>
    public int? FiCreadoPor { get; set; }
    public int? FiRevisadoPor { get; set; }
    public string? FcRevisadoPorNombre { get; set; }
    public DateTime? FdRevisado { get; set; }
}

/// <summary>Cambio de estado de una solicitud (bitácora).</summary>
public class MontacargasSolicitudBitacoraModelo
{
    public int FiId { get; set; }
    public int? FiEstadoAnteriorId { get; set; }
    public string? FcEstadoAnteriorNombre { get; set; }
    public int FiEstadoId { get; set; }
    public string FcEstadoNombre { get; set; } = "";
    public string FcEstadoColor { get; set; } = "#6c757d";
    public string? FcComentario { get; set; }
    public int? FiUsuarioId { get; set; }
    public string? FcUsuarioNombre { get; set; }
    public DateTime FdFecha { get; set; }
}

public class MontacargasSolicitudObtenerResultado
{
    public RespuestaSp Cabecera { get; set; } = new();
    public MontacargasSolicitudModelo? Solicitud { get; set; }
    public List<MontacargasSolicitudBitacoraModelo> Bitacora { get; set; } = new();
}

/// <summary>
/// Alcance del usuario en sesión (sp_montacargas_alcance, mig 157; lo calcula la BD, nunca el navegador).
/// FcNivel: TODAS, SUCURSAL o PROPIOS. FiSucursalId: sucursal del alcance (null = todas).
/// Callers: MontacargasServicio.AlcanceAsync / MontacargasController (combos y botones).
/// </summary>
public class MontacargasAlcanceModelo
{
    public string FcNivel { get; set; } = "PROPIOS";
    public int? FiSucursalId { get; set; }
    public bool FbPuedeRevisar { get; set; }
    public bool FbGestion { get; set; }
    public bool FbUsuarios { get; set; }
    /// <summary>Puede aprobar sus propias solicitudes (ADMIN y MONTACARGAS_ADMIN).</summary>
    public bool FbAutoAprobar { get; set; }
}

/// <summary>Datos de entrada de un registro (lo arma el servicio; el repositorio lo pasa al SP).</summary>
public class MontacargasRegistroEntrada
{
    public int FiMontacargasId { get; set; }
    public string FcTipo { get; set; } = "";
    public string FcTurno { get; set; } = "";
    public decimal? FnHorometro { get; set; }
    public string? FcResultado { get; set; }
    public bool? FbAnomalia { get; set; }
    public string? FcDescripcionFalla { get; set; }
    public string? FcDetalleRuido { get; set; }
    public string? FcPuedeOperar { get; set; }
    public decimal? FnLibrasGas { get; set; }
    public bool? FbCondicionInsegura { get; set; }
    public int? FiMotivoTrasladoId { get; set; }
    public int? FiSucursalOrigenId { get; set; }
    public string? FcAreaOrigen { get; set; }
    public int? FiSucursalDestinoId { get; set; }
    public string? FcAreaDestino { get; set; }
    public string? FcResponsable { get; set; }
    public int? FiCondicionId { get; set; }
    public string? FcAutoriza { get; set; }
    public string? FcObservaciones { get; set; }
    /// <summary>Respuestas: opción → BUENO/MALO/NA (checklist) o SI (zona de falla).</summary>
    public Dictionary<int, string> Respuestas { get; set; } = new();
}

/// <summary>Fila de sp_montacargas_sucursal_listar (mig 164): lista propia del módulo, ya ordenada.
/// FbActivo = false: solo para registros/equipos viejos y filtros; no se escoge para nada nuevo.</summary>
public class MontacargasSucursalModelo : FM.OrigenDatos.Modelos.Catalogos.CatalogoItemModelo
{
    public bool FbActivo { get; set; }
}

/// <summary>Fila de la pantalla Montacargas > Sucursales (sp_montacargas_sucursal_admin_listar, mig 165).</summary>
public class MontacargasSucursalAdminModelo
{
    public int FiId { get; set; }
    public string? FcCodigo { get; set; }
    public string FcNombre { get; set; } = "";
    public int FiOrden { get; set; }
    public bool FbActivo { get; set; }
    public bool FbSoloMontacargas { get; set; }
    public bool FbActivoCatalogo { get; set; }
    public int FiEquipos { get; set; }
}

public class MontacargasSucursalAdminResultado
{
    public RespuestaSp Cabecera { get; set; } = new();
    public List<MontacargasSucursalAdminModelo> Lista { get; set; } = new();
    /// <summary>Sucursales del catálogo general que todavía no están en la lista del módulo.</summary>
    public List<MontacargasSucursalAdminModelo> Disponibles { get; set; } = new();
}
