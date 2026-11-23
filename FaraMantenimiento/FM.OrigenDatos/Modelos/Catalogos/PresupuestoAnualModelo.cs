namespace FM.OrigenDatos.Modelos.Catalogos;

// Callers: CatalogoRepositorio.PresupuestoAnual*; CatalogoServicio; CatalogosController tipo=presupuestosanuales
// API: sp_catalogo_presupuestoanual_* (mig 144)
// Schema: fiAnio + fiSucursalId + fiCategoriaId → fnMontoAprobado LPS
// User: "Punto 19: presupuesto anual por sucursal y categoría. Catálogo/pantalla para cargar el monto aprobado..."

public class PresupuestoAnualModelo
{
    public int FiId { get; set; }
    public int FiAnio { get; set; }
    public int FiSucursalId { get; set; }
    public string? FcSucursalCodigo { get; set; }
    public string? FcSucursalNombre { get; set; }
    public int FiCategoriaId { get; set; }
    public string? FcCategoriaCodigo { get; set; }
    public string? FcCategoriaNombre { get; set; }
    public decimal FnMontoAprobado { get; set; }
    public bool FbActivo { get; set; }
    public DateTime FdCreado { get; set; }
    public DateTime? FdModificado { get; set; }
}
