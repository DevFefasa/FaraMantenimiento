namespace FM.OrigenDatos.Modelos.Sap;

// Callers: SapHanaRepositorio; SapServicio; TicketsController BuscarArticulosSap/BuscarProveedoresSap
// API: DTOs lectura OITM (ItemCode/ItemName/unidad/existencia/AvgPrice) y OCRD CardType=S
// Confirm: Glob **/Modelos/Sap/** vacío
// Fields: FcCodigo, FcNombre, FcUnidad, FnExistencia, FnCostoPromedio; FbConfigurado/FcMensaje
// User instruction: "materiales y proveedores desde SAP Business One (HANA), SOLO LECTURA"

public class SapArticuloModelo
{
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public string? FcUnidad { get; set; }
    public decimal FnExistencia { get; set; }
    /// <summary>Precio de lista de autoconsumo (ITM1). 0 si no hay lista configurada o el artículo no tiene precio.</summary>
    public decimal FnPrecioAutoconsumo { get; set; }
    /// <summary>No usar en UI como precio de venta. Se mantiene por compatibilidad (bodegas AvgPrice).</summary>
    public decimal FnCostoPromedio { get; set; }
}

/// <summary>Resultado de búsqueda de artículos con bandera de si se muestra precio de autoconsumo.</summary>
public class SapBusquedaArticulosResultado : SapBusquedaResultado<SapArticuloModelo>
{
    public bool FbMostrarPrecio { get; set; }
}

public class SapProveedorModelo
{
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
}

public class SapBusquedaResultado<T>
{
    public bool FbConfigurado { get; set; }
    public string? FcMensaje { get; set; }
    public IReadOnlyList<T> Datos { get; set; } = Array.Empty<T>();
}

/// <summary>Existencia del artículo por bodega (OITW + OWHS). Reunión 2026-11-17: el material indica de qué bodega sale.</summary>
public class SapBodegaModelo
{
    public string FcCodigo { get; set; } = "";
    public string FcNombre { get; set; } = "";
    public decimal FnExistencia { get; set; }
    public decimal FnCostoPromedio { get; set; }
}
