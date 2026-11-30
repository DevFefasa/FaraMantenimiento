using FM.OrigenDatos.Modelos.Adjunto;
using FM.OrigenDatos.Modelos.Catalogos;
using FM.OrigenDatos.Modelos.Montacargas;

namespace FaraMantenimiento.ViewModels.Montacargas;

// Callers: MontacargasController + Views/Montacargas/*

/// <summary>Formulario de registro (inspección, anomalía, gas, salida, recepción).</summary>
public class MontacargasRegistroViewModel
{
    public int FiMontacargasId { get; set; }
    public string FcTipo { get; set; } = "";
    public string FcTurno { get; set; } = "";
    public decimal? FnHorometro { get; set; }

    /// <summary>Checklist: opción → BUENO / MALO / NA (name="Chk[fiOpcionId]").</summary>
    public Dictionary<int, string> Chk { get; set; } = new();
    public string? FbAnomalia { get; set; }          // "1" / "0"
    public string? FcDescripcionFalla { get; set; }
    public string? FcDetalleRuido { get; set; }
    public string? FcResultado { get; set; }

    public List<int> Zonas { get; set; } = new();
    public string? FcDescripcionAnomalia { get; set; }
    public string? FcPuedeOperar { get; set; }

    public decimal? FnLibrasGas { get; set; }
    public string? FbCondicionInsegura { get; set; } // "1" / "0"

    public int? FiMotivoTrasladoId { get; set; }
    public int? FiSucursalOrigenId { get; set; }
    public string? FcAreaOrigen { get; set; }
    public int? FiSucursalDestinoId { get; set; }
    public string? FcAreaDestino { get; set; }
    public string? FcResponsable { get; set; }
    public int? FiCondicionId { get; set; }
    public string? FcAutoriza { get; set; }

    public string? FcObservaciones { get; set; }

    // Datos de pantalla (no se envían)
    public List<MontacargasModelo> Equipos { get; set; } = new();
    public List<MontacargasOpcionModelo> Opciones { get; set; } = new();
    public List<CatalogoItemModelo> Sucursales { get; set; } = new();
    public string OperadorNombre { get; set; } = "";
}

public class MontacargasListaViewModel
{
    public DateTime? Desde { get; set; }
    public DateTime? Hasta { get; set; }
    public int? SucursalId { get; set; }
    public int? MontacargasId { get; set; }
    public string? Tipo { get; set; }
    public bool VeTodos { get; set; }
    public List<MontacargasRegistroListaModelo> Registros { get; set; } = new();
    public List<MontacargasModelo> Equipos { get; set; } = new();
    public List<CatalogoItemModelo> Sucursales { get; set; } = new();
}

public class MontacargasDetalleViewModel
{
    public MontacargasRegistroModelo Registro { get; set; } = new();
    public List<MontacargasRegistroDetalleModelo> Detalle { get; set; } = new();
    /// <summary>Fotos y videos del registro (adjuntos de la entidad MONTACARGAS).</summary>
    public List<AdjuntoModelo> Fotos { get; set; } = new();
    /// <summary>Solicitud creada por este registro (null si no reportó falla).</summary>
    public MontacargasSolicitudModelo? Solicitud { get; set; }
}

/// <summary>Bandeja de solicitudes (Montacargas/Solicitudes).</summary>
public class MontacargasSolicitudesViewModel
{
    public int? EstadoId { get; set; }
    public int? SucursalId { get; set; }
    public int? MontacargasId { get; set; }
    public DateTime? Desde { get; set; }
    public DateTime? Hasta { get; set; }
    /// <summary>Revisión o gestión: ve todas; el operador solo las de sus registros.</summary>
    public bool VeTodas { get; set; }
    public List<MontacargasSolicitudModelo> Solicitudes { get; set; } = new();
    public List<MontacargasEstadoModelo> Estados { get; set; } = new();
    public List<MontacargasModelo> Equipos { get; set; } = new();
    public List<CatalogoItemModelo> Sucursales { get; set; } = new();
}

/// <summary>Detalle de una solicitud (Montacargas/Solicitud/{id}).</summary>
public class MontacargasSolicitudViewModel
{
    public MontacargasSolicitudModelo Solicitud { get; set; } = new();
    public MontacargasRegistroModelo? Registro { get; set; }
    public List<MontacargasRegistroDetalleModelo> Detalle { get; set; } = new();
    public List<MontacargasSolicitudBitacoraModelo> Bitacora { get; set; } = new();
    public List<AdjuntoModelo> Fotos { get; set; } = new();
    /// <summary>Estados a los que se puede pasar desde el actual (vacío si no tiene MONTACARGAS_REVISION).</summary>
    public List<MontacargasEstadoModelo> Transiciones { get; set; } = new();
    public bool PuedeRevisar { get; set; }
}

public class MontacargasEquipoViewModel
{
    public int? FiId { get; set; }
    public string? FcCodigo { get; set; }
    public string? FcNombre { get; set; }
    public int FiSucursalId { get; set; }
    public int? FiUbicacionId { get; set; }
    public int? FiActivoId { get; set; }
    public string? FcMarca { get; set; }
    public string? FcModelo { get; set; }
    public string? FcBodega { get; set; }
    public string? FcCombustible { get; set; }
    public decimal? FnHorometro { get; set; }
}
