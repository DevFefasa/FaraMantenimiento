using FM.OrigenDatos.Modelos.Sap;
using FM.OrigenDatos.Repositorios;
using Microsoft.Extensions.Logging;

namespace FM.Programacion.Servicios;

// Callers: TicketsController (BuscarArticulosSap, BuscarProveedoresSap)
// API: BuscarArticulosAsync / BuscarProveedoresAsync — solo lectura; sin escritura SAP
// Schema/config: ConnectionStrings:SapHana + Sap:Esquema vía SapHanaRepositorio
// Precio: solo lista SAP_LISTA_PRECIO_AUTOCONSUMO (no precio de venta).
// Cancelación: OperationCanceledException se re-lanza (autocompletar cancela la búsqueda anterior).

public class SapServicio
{
    public const string ClaveListaPrecioAutoconsumo = "SAP_LISTA_PRECIO_AUTOCONSUMO";

    private readonly SapHanaRepositorio _sap;
    private readonly CatalogoRepositorio _catalogos;
    private readonly ILogger<SapServicio> _log;

    public SapServicio(SapHanaRepositorio sap, CatalogoRepositorio catalogos, ILogger<SapServicio> log)
    {
        _sap = sap;
        _catalogos = catalogos;
        _log = log;
    }

    public bool EstaConfigurado => _sap.EstaConfigurado;

    /// <summary>Número de lista ITM1 si el parámetro tiene valor; null si está vacío (no mostrar precio).</summary>
    public async Task<int?> ObtenerListaPrecioAutoconsumoAsync(CancellationToken ct = default)
    {
        var par = await _catalogos.ParametroListarAsync(true, ct);
        if (!par.FbSucces) return null;
        var valor = par.Datos.FirstOrDefault(p =>
            string.Equals(p.FcClave, ClaveListaPrecioAutoconsumo, StringComparison.OrdinalIgnoreCase))?.FcValor;
        if (string.IsNullOrWhiteSpace(valor)) return null;
        return int.TryParse(valor.Trim(), out var n) && n > 0 ? n : null;
    }

    public async Task<SapBusquedaArticulosResultado> BuscarArticulosAsync(string? q, CancellationToken ct = default)
    {
        var lista = await ObtenerListaPrecioAutoconsumoAsync(ct);
        try
        {
            var r = await _sap.BuscarArticulosAsync(q, 30, lista, ct);
            return new SapBusquedaArticulosResultado
            {
                FbConfigurado = r.FbConfigurado,
                FcMensaje = r.FcMensaje,
                Datos = r.Datos,
                FbMostrarPrecio = lista is > 0
            };
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw; // el cliente canceló (nueva búsqueda o cerró la página): no es un error de SAP
        }
        catch (Exception ex)
        {
            _log.LogWarning(ex, "Error al buscar artículos en SAP");
            return new SapBusquedaArticulosResultado
            {
                FbConfigurado = true,
                FcMensaje = "No se pudo consultar SAP. Intente de nuevo o avise a IT.",
                Datos = Array.Empty<SapArticuloModelo>(),
                FbMostrarPrecio = lista is > 0
            };
        }
    }

    public async Task<SapBusquedaResultado<SapBodegaModelo>> BodegasArticuloAsync(string? itemCode, CancellationToken ct = default)
    {
        try
        {
            return await _sap.BodegasArticuloAsync(itemCode, ct);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw; // el cliente canceló (nueva búsqueda o cerró la página): no es un error de SAP
        }
        catch (Exception ex)
        {
            _log.LogWarning(ex, "Error al consultar bodegas en SAP");
            return new SapBusquedaResultado<SapBodegaModelo>
            {
                FbConfigurado = true,
                FcMensaje = "No se pudo consultar las bodegas en SAP.",
                Datos = Array.Empty<SapBodegaModelo>()
            };
        }
    }

    public async Task<SapBusquedaResultado<SapProveedorModelo>> BuscarProveedoresAsync(string? q, CancellationToken ct = default)
    {
        try
        {
            return await _sap.BuscarProveedoresAsync(q, 30, ct);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw; // el cliente canceló (nueva búsqueda o cerró la página): no es un error de SAP
        }
        catch (Exception ex)
        {
            _log.LogWarning(ex, "Error al buscar proveedores en SAP");
            return new SapBusquedaResultado<SapProveedorModelo>
            {
                FbConfigurado = true,
                FcMensaje = "No se pudo consultar SAP. Intente de nuevo o avise a IT.",
                Datos = Array.Empty<SapProveedorModelo>()
            };
        }
    }
}
