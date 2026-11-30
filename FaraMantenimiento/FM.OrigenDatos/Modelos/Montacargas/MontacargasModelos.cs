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
