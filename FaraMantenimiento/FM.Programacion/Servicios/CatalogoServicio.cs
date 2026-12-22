using ClosedXML.Excel;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Catalogos;
using FM.OrigenDatos.Repositorios;
using Microsoft.AspNetCore.Http;

namespace FM.Programacion.Servicios;

// Callers: CatalogosController, TicketsController, ReportesController, DashboardController, PreventivosController
// API: ObtenerCombosAsync (único) + CRUD catálogos + CargarActivosExcelAsync / PlantillaActivos
// User instruction: unificar combos + implementar SP 13-19 + carga masiva Excel ClosedXML

public class CatalogoServicio
{
    private readonly CatalogoRepositorio _repo;

    public CatalogoServicio(CatalogoRepositorio repo) => _repo = repo;

    public Task<(RespuestaSp Cabecera, CatalogoCombosModelo Combos)> ObtenerCombosAsync(CancellationToken ct = default) =>
        _repo.ObtenerCombosAsync(ct);

    /// <summary>Adapta combos al modelo legacy de Reportes/Dashboard (Views/Reportes no se tocan).</summary>
    public FM.OrigenDatos.Modelos.Catalogo.CatalogoCombosModelo ACombosReporte(CatalogoCombosModelo c) => new()
    {
        Regiones = MapItems(c.Regiones),
        Sucursales = MapItems(c.Sucursales),
        Tipos = MapItems(c.Tipos),
        Categorias = MapItems(c.Categorias),
        Prioridades = MapItems(c.Prioridades),
        Estados = MapItems(c.Estados),
        Tecnicos = MapItems(c.Tecnicos),
        Proveedores = MapItems(c.Proveedores),
        Activos = MapItems(c.Activos),
        Ubicaciones = MapItems(c.Ubicaciones),
        Areas = MapItems(c.Areas),
        Departamentos = MapItems(c.Departamentos)
    };

    private static List<FM.OrigenDatos.Modelos.Catalogo.CatalogoItemModelo> MapItems(IEnumerable<CatalogoItemModelo> src) =>
        src.Select(x => new FM.OrigenDatos.Modelos.Catalogo.CatalogoItemModelo
        {
            FiId = x.FiId,
            FcCodigo = x.FcCodigo,
            FcNombre = x.FcNombre,
            FiRegionId = x.FiRegionId,
            FiSucursalId = x.FiSucursalId,
            FiAreaId = x.FiAreaId,
            FcTipo = x.FcTipo,
            FbEsPreventivo = x.FbEsPreventivo,
            FiOrden = x.FiOrden ?? 0
        }).ToList();

    public Task<RespuestaSp<RegionModelo>> RegionListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.RegionListarAsync(soloActivos, ct);
    public Task<RespuestaSp<RegionModelo>> RegionObtenerAsync(int id, CancellationToken ct = default) => _repo.RegionObtenerAsync(id, ct);
    public Task<RespuestaSp> RegionGuardarAsync(int? id, string codigo, string nombre, int usuarioId, CancellationToken ct = default) => _repo.RegionGuardarAsync(id, codigo, nombre, usuarioId, ct);
    public Task<RespuestaSp> RegionActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.RegionActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<SucursalModelo>> SucursalListarAsync(bool soloActivos = false, int? regionId = null, CancellationToken ct = default) => _repo.SucursalListarAsync(soloActivos, regionId, ct);
    public Task<RespuestaSp<SucursalModelo>> SucursalObtenerAsync(int id, CancellationToken ct = default) => _repo.SucursalObtenerAsync(id, ct);
    public Task<RespuestaSp> SucursalGuardarAsync(int? id, string codigo, string nombre, string tipo, int regionId, string? direccion, string? telefono, int usuarioId, CancellationToken ct = default) =>
        _repo.SucursalGuardarAsync(id, codigo, nombre, tipo, regionId, direccion, telefono, usuarioId, ct);
    public Task<RespuestaSp> SucursalActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.SucursalActivarAsync(id, activo, usuarioId, ct);

    // Callers: CatalogosController. Schema: sp_catalogo_edificio_*, ubicacion.fiEdificioId (mig 123).
    // User: "CRUD de edificios en Catalogos... ubicaciones se pueda elegir el edificio"
    public Task<RespuestaSp<EdificioModelo>> EdificioListarAsync(bool soloActivos = false, int? sucursalId = null, CancellationToken ct = default) => _repo.EdificioListarAsync(soloActivos, sucursalId, ct);
    public Task<RespuestaSp<EdificioModelo>> EdificioObtenerAsync(int id, CancellationToken ct = default) => _repo.EdificioObtenerAsync(id, ct);
    public Task<RespuestaSp> EdificioGuardarAsync(int? id, string codigo, string nombre, string tipo, int sucursalId, int usuarioId, CancellationToken ct = default) =>
        _repo.EdificioGuardarAsync(id, codigo, nombre, tipo, sucursalId, usuarioId, ct);
    public Task<RespuestaSp> EdificioActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.EdificioActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<UbicacionModelo>> UbicacionListarAsync(bool soloActivos = false, int? sucursalId = null, CancellationToken ct = default) => _repo.UbicacionListarAsync(soloActivos, sucursalId, ct);
    public Task<RespuestaSp<UbicacionModelo>> UbicacionObtenerAsync(int id, CancellationToken ct = default) => _repo.UbicacionObtenerAsync(id, ct);
    public Task<RespuestaSp> UbicacionGuardarAsync(int? id, string codigo, string nombre, int sucursalId, int? edificioId, int usuarioId, CancellationToken ct = default) =>
        _repo.UbicacionGuardarAsync(id, codigo, nombre, sucursalId, edificioId, usuarioId, ct);
    public Task<RespuestaSp> UbicacionActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.UbicacionActivarAsync(id, activo, usuarioId, ct);

    /// <summary>"+" de Ubicación en Tickets/Crear (mig 171): devuelve la ubicación activa con ese nombre en la
    /// sucursal/edificio o la crea con código automático. Datos trae la ubicación resultante.</summary>
    public async Task<RespuestaSp<UbicacionModelo>> UbicacionObtenerOCrearAsync(int sucursalId, int? edificioId, string nombre, int usuarioId, CancellationToken ct = default)
    {
        nombre = (nombre ?? "").Trim();
        if (nombre.Length == 0)
            return new RespuestaSp<UbicacionModelo> { FiCodigo = 400, FcMensaje = "El nombre del lugar es obligatorio" };
        if (nombre.Length > 150)
            return new RespuestaSp<UbicacionModelo> { FiCodigo = 400, FcMensaje = "El nombre del lugar no puede exceder 150 caracteres" };

        var existente = await _repo.UbicacionBuscarNombreAsync(sucursalId, edificioId, nombre, ct);
        if (existente.FbSucces && existente.Datos.Count > 0)
        {
            existente.FcMensaje = "El lugar ya existía; se seleccionó";
            return existente;
        }

        var resp = await _repo.UbicacionGuardarAsync(null, "", nombre, sucursalId, edificioId, usuarioId, ct);
        var salida = new RespuestaSp<UbicacionModelo> { FiCodigo = resp.FiCodigo, FcMensaje = resp.FcMensaje, FbSucces = resp.FbSucces, FjData = resp.FjData };
        if (resp.FbSucces)
            salida.Datos = (await _repo.UbicacionBuscarNombreAsync(sucursalId, edificioId, nombre, ct)).Datos;
        return salida;
    }

    public Task<RespuestaSp<ActivoModelo>> ActivoListarAsync(bool soloActivos = false, int? sucursalId = null, int? categoriaId = null, CancellationToken ct = default) =>
        _repo.ActivoListarAsync(soloActivos, sucursalId, categoriaId, ct);
    public Task<RespuestaSp<ActivoModelo>> ActivoObtenerAsync(int id, CancellationToken ct = default) => _repo.ActivoObtenerAsync(id, ct);
    public Task<RespuestaSp> ActivoGuardarAsync(int? id, string? codigo, string nombre, string? marca, string? modelo, string? serie, string? inventario, int sucursalId, int? ubicacionId, int? categoriaId, DateTime? fechaInstalacion, int usuarioId, CancellationToken ct = default) =>
        _repo.ActivoGuardarAsync(id, codigo, nombre, marca, modelo, serie, inventario, sucursalId, ubicacionId, categoriaId, fechaInstalacion, usuarioId, ct);
    public Task<RespuestaSp> ActivoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.ActivoActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<TipoMantenimientoModelo>> TipoListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.TipoListarAsync(soloActivos, ct);
    public Task<RespuestaSp<TipoMantenimientoModelo>> TipoObtenerAsync(int id, CancellationToken ct = default) => _repo.TipoObtenerAsync(id, ct);
    public Task<RespuestaSp> TipoGuardarAsync(int? id, string codigo, string nombre, bool reqAprob, bool prev, bool post, bool reqFecha, int orden, int usuarioId, CancellationToken ct = default) =>
        _repo.TipoGuardarAsync(id, codigo, nombre, reqAprob, prev, post, reqFecha, orden, usuarioId, ct);
    public Task<RespuestaSp> TipoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.TipoActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<CategoriaModelo>> CategoriaListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.CategoriaListarAsync(soloActivos, ct);
    public Task<RespuestaSp<CategoriaModelo>> CategoriaObtenerAsync(int id, CancellationToken ct = default) => _repo.CategoriaObtenerAsync(id, ct);
    public Task<RespuestaSp> CategoriaGuardarAsync(int? id, string codigo, string nombre, int orden, int usuarioId, CancellationToken ct = default) => _repo.CategoriaGuardarAsync(id, codigo, nombre, orden, usuarioId, ct);
    public Task<RespuestaSp> CategoriaActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.CategoriaActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<PrioridadModelo>> PrioridadListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.PrioridadListarAsync(soloActivos, ct);
    public Task<RespuestaSp<PrioridadModelo>> PrioridadObtenerAsync(int id, CancellationToken ct = default) => _repo.PrioridadObtenerAsync(id, ct);
    public Task<RespuestaSp> PrioridadGuardarAsync(int? id, string codigo, string nombre, int horasResp, int horasSol, string? color, int orden, int usuarioId, CancellationToken ct = default) =>
        _repo.PrioridadGuardarAsync(id, codigo, nombre, horasResp, horasSol, color, orden, usuarioId, ct);
    public Task<RespuestaSp> PrioridadActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.PrioridadActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<EstadoModelo>> EstadoListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.EstadoListarAsync(soloActivos, ct);
    public Task<RespuestaSp<EstadoModelo>> EstadoObtenerAsync(int id, CancellationToken ct = default) => _repo.EstadoObtenerAsync(id, ct);
    public Task<RespuestaSp> EstadoGuardarAsync(int? id, string codigo, string nombre, int orden, string? color, bool final, int usuarioId, CancellationToken ct = default) =>
        _repo.EstadoGuardarAsync(id, codigo, nombre, orden, color, final, usuarioId, ct);
    public Task<RespuestaSp> EstadoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.EstadoActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<MotivoEsperaModelo>> MotivoListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.MotivoListarAsync(soloActivos, ct);
    public Task<RespuestaSp<MotivoEsperaModelo>> MotivoObtenerAsync(int id, CancellationToken ct = default) => _repo.MotivoObtenerAsync(id, ct);
    public Task<RespuestaSp> MotivoGuardarAsync(int? id, string codigo, string nombre, int orden, int usuarioId, CancellationToken ct = default) => _repo.MotivoGuardarAsync(id, codigo, nombre, orden, usuarioId, ct);
    public Task<RespuestaSp> MotivoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.MotivoActivarAsync(id, activo, usuarioId, ct);
    // Mig 133: motivos de rechazo y categorías contables.
    public Task<RespuestaSp<CatalogoDescripcionModelo>> MotivoRechazoListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.DescripcionListarAsync(CatalogoRepositorio.TablaMotivoRechazo, soloActivos, ct);
    public Task<RespuestaSp<CatalogoDescripcionModelo>> MotivoRechazoObtenerAsync(int id, CancellationToken ct = default) => _repo.DescripcionObtenerAsync(CatalogoRepositorio.TablaMotivoRechazo, id, ct);
    public Task<RespuestaSp> MotivoRechazoGuardarAsync(int? id, string codigo, string nombre, string? descripcion, int orden, int usuarioId, CancellationToken ct = default) =>
        _repo.DescripcionGuardarAsync(CatalogoRepositorio.TablaMotivoRechazo, id, codigo, nombre, descripcion, orden, usuarioId, ct);
    public Task<RespuestaSp> MotivoRechazoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.DescripcionActivarAsync(CatalogoRepositorio.TablaMotivoRechazo, id, activo, usuarioId, ct);
    public Task<RespuestaSp<CatalogoDescripcionModelo>> CategoriaContableListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.DescripcionListarAsync(CatalogoRepositorio.TablaCategoriaContable, soloActivos, ct);
    public Task<RespuestaSp<CatalogoDescripcionModelo>> CategoriaContableObtenerAsync(int id, CancellationToken ct = default) => _repo.DescripcionObtenerAsync(CatalogoRepositorio.TablaCategoriaContable, id, ct);
    public Task<RespuestaSp> CategoriaContableGuardarAsync(int? id, string codigo, string nombre, string? descripcion, int orden, int usuarioId, CancellationToken ct = default) =>
        _repo.DescripcionGuardarAsync(CatalogoRepositorio.TablaCategoriaContable, id, codigo, nombre, descripcion, orden, usuarioId, ct);
    public Task<RespuestaSp> CategoriaContableActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.DescripcionActivarAsync(CatalogoRepositorio.TablaCategoriaContable, id, activo, usuarioId, ct);

    public Task<RespuestaSp<MotivoEsperaModelo>> MedidaListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.MedidaListarAsync(soloActivos, ct);
    public Task<RespuestaSp<MotivoEsperaModelo>> MedidaObtenerAsync(int id, CancellationToken ct = default) => _repo.MedidaObtenerAsync(id, ct);
    public Task<RespuestaSp> MedidaGuardarAsync(int? id, string codigo, string nombre, int orden, int usuarioId, CancellationToken ct = default) => _repo.MedidaGuardarAsync(id, codigo, nombre, orden, usuarioId, ct);
    public Task<RespuestaSp> MedidaActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.MedidaActivarAsync(id, activo, usuarioId, ct);
    // Mig 170: elementos del problema
    public Task<RespuestaSp<MotivoEsperaModelo>> ElementoListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.ElementoListarAsync(soloActivos, ct);
    public Task<RespuestaSp<MotivoEsperaModelo>> ElementoObtenerAsync(int id, CancellationToken ct = default) => _repo.ElementoObtenerAsync(id, ct);
    public Task<RespuestaSp> ElementoGuardarAsync(int? id, string codigo, string nombre, int orden, int usuarioId, CancellationToken ct = default) => _repo.ElementoGuardarAsync(id, codigo, nombre, orden, usuarioId, ct);
    public Task<RespuestaSp> ElementoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.ElementoActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<ProveedorModelo>> ProveedorListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.ProveedorListarAsync(soloActivos, ct);
    public Task<RespuestaSp<ProveedorModelo>> ProveedorObtenerAsync(int id, CancellationToken ct = default) => _repo.ProveedorObtenerAsync(id, ct);
    public Task<RespuestaSp> ProveedorGuardarAsync(int? id, string codigo, string nombre, string? rtn, string? contacto, string? telefono, string? correo, string? especialidad, int usuarioId, CancellationToken ct = default) =>
        _repo.ProveedorGuardarAsync(id, codigo, nombre, rtn, contacto, telefono, correo, especialidad, usuarioId, ct);
    public Task<RespuestaSp> ProveedorActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.ProveedorActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<TecnicoModelo>> TecnicoListarAsync(bool soloActivos = false, int? categoriaId = null, CancellationToken ct = default) => _repo.TecnicoListarAsync(soloActivos, categoriaId, ct);
    public Task<RespuestaSp<TecnicoModelo>> TecnicoObtenerAsync(int id, CancellationToken ct = default) => _repo.TecnicoObtenerAsync(id, ct);
    public Task<RespuestaSp> TecnicoGuardarAsync(int? id, string codigo, string nombre, int? usuarioRef, string? telefono, int? categoriaId, int usuarioId, CancellationToken ct = default) =>
        _repo.TecnicoGuardarAsync(id, codigo, nombre, usuarioRef, telefono, categoriaId, usuarioId, ct);
    public Task<RespuestaSp> TecnicoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.TecnicoActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<ParametroModelo>> ParametroListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.ParametroListarAsync(soloActivos, ct);
    public Task<RespuestaSp<ParametroModelo>> ParametroObtenerAsync(int id, CancellationToken ct = default) => _repo.ParametroObtenerAsync(id, ct);
    public Task<RespuestaSp> ParametroGuardarAsync(int? id, string clave, string valor, string? descripcion, int usuarioId, CancellationToken ct = default) =>
        _repo.ParametroGuardarAsync(id, clave, valor, descripcion, usuarioId, ct);
    public Task<RespuestaSp> ParametroActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.ParametroActivarAsync(id, activo, usuarioId, ct);

    // Niveles de aprobación de presupuestos (mig 119): quién aprueba cada nivel (rol o usuario) y su monto límite.
    public Task<RespuestaSp<PresupuestoNivelCatalogoModelo>> PresupuestoNivelListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.PresupuestoNivelListarAsync(soloActivos, ct);
    public Task<RespuestaSp<PresupuestoNivelCatalogoModelo>> PresupuestoNivelObtenerAsync(int id, CancellationToken ct = default) => _repo.PresupuestoNivelObtenerAsync(id, ct);
    public Task<RespuestaSp> PresupuestoNivelGuardarAsync(int? id, int nivel, string nombre, int? rolId, int? usuarioRef, string? montoLimite, int usuarioId, CancellationToken ct = default) =>
        _repo.PresupuestoNivelGuardarAsync(id, nivel, nombre, rolId, usuarioRef, montoLimite, usuarioId, ct);
    public Task<RespuestaSp> PresupuestoNivelActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.PresupuestoNivelActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<AreaModelo>> AreaListarAsync(bool soloActivos = false, CancellationToken ct = default) => _repo.AreaListarAsync(soloActivos, ct);
    public Task<RespuestaSp<AreaModelo>> AreaObtenerAsync(int id, CancellationToken ct = default) => _repo.AreaObtenerAsync(id, ct);
    public Task<RespuestaSp> AreaGuardarAsync(int? id, string codigo, string nombre, int usuarioId, CancellationToken ct = default) => _repo.AreaGuardarAsync(id, codigo, nombre, usuarioId, ct);
    public Task<RespuestaSp> AreaActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.AreaActivarAsync(id, activo, usuarioId, ct);

    public Task<RespuestaSp<DepartamentoModelo>> DepartamentoListarAsync(bool soloActivos = false, int? areaId = null, CancellationToken ct = default) => _repo.DepartamentoListarAsync(soloActivos, areaId, ct);
    public Task<RespuestaSp<DepartamentoModelo>> DepartamentoObtenerAsync(int id, CancellationToken ct = default) => _repo.DepartamentoObtenerAsync(id, ct);
    public Task<RespuestaSp> DepartamentoGuardarAsync(int? id, string codigo, string nombre, int areaId, int usuarioId, CancellationToken ct = default) =>
        _repo.DepartamentoGuardarAsync(id, codigo, nombre, areaId, usuarioId, ct);
    public Task<RespuestaSp> DepartamentoActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) => _repo.DepartamentoActivarAsync(id, activo, usuarioId, ct);

    // Mig 144: presupuesto anual por año + sucursal + categoría.
    public Task<RespuestaSp<PresupuestoAnualModelo>> PresupuestoAnualListarAsync(bool soloActivos = false, int? anio = null, int? sucursalId = null, int? categoriaId = null, CancellationToken ct = default) =>
        _repo.PresupuestoAnualListarAsync(soloActivos, anio, sucursalId, categoriaId, ct);
    public Task<RespuestaSp<PresupuestoAnualModelo>> PresupuestoAnualObtenerAsync(int id, CancellationToken ct = default) => _repo.PresupuestoAnualObtenerAsync(id, ct);
    public Task<RespuestaSp> PresupuestoAnualGuardarAsync(int? id, int anio, int sucursalId, int categoriaId, decimal montoAprobado, int usuarioId, CancellationToken ct = default) =>
        _repo.PresupuestoAnualGuardarAsync(id, anio, sucursalId, categoriaId, montoAprobado, usuarioId, ct);
    public Task<RespuestaSp> PresupuestoAnualActivarAsync(int id, bool activo, int usuarioId, CancellationToken ct = default) =>
        _repo.PresupuestoAnualActivarAsync(id, activo, usuarioId, ct);

    public byte[] PlantillaActivosExcel()
    {
        using var wb = new XLWorkbook();
        var ws = wb.Worksheets.Add("Activos");
        var headers = new[] { "Codigo", "Nombre", "Marca", "Modelo", "Serie", "CodigoSucursal", "CodigoUbicacion", "CodigoCategoria", "FechaInstalacion" };
        for (var i = 0; i < headers.Length; i++) ws.Cell(1, i + 1).Value = headers[i];
        ws.Row(1).Style.Font.Bold = true;
        ws.Cell(2, 1).Value = "ACT-EJEMPLO";
        ws.Cell(2, 2).Value = "Equipo ejemplo";
        ws.Cell(2, 6).Value = "SPS_PRUEBA";
        using var ms = new MemoryStream();
        wb.SaveAs(ms);
        return ms.ToArray();
    }

    public async Task<RespuestaSp> CargarActivosExcelAsync(IFormFile archivo, int usuarioId, CancellationToken ct = default)
    {
        if (archivo == null || archivo.Length == 0)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Debe seleccionar un archivo Excel", FbSucces = false };

        var sucursales = (await _repo.SucursalListarAsync(true, null, ct)).Datos;
        var ubicaciones = (await _repo.UbicacionListarAsync(true, null, ct)).Datos;
        var categorias = (await _repo.CategoriaListarAsync(true, ct)).Datos;
        var ok = 0; var errores = new List<string>();

        await using var stream = archivo.OpenReadStream();
        using var wb = new XLWorkbook(stream);
        var ws = wb.Worksheets.First();
        var filas = ws.RangeUsed()?.RowsUsed().Skip(1) ?? Enumerable.Empty<IXLRangeRow>();

        foreach (var row in filas)
        {
            var codigo = row.Cell(1).GetString().Trim();
            var nombre = row.Cell(2).GetString().Trim();
            if (string.IsNullOrWhiteSpace(codigo) || string.IsNullOrWhiteSpace(nombre))
            {
                errores.Add($"Fila {row.RowNumber()}: código y nombre son obligatorios");
                continue;
            }
            var marca = NullIfEmpty(row.Cell(3).GetString());
            var modelo = NullIfEmpty(row.Cell(4).GetString());
            var serie = NullIfEmpty(row.Cell(5).GetString());
            var codSuc = row.Cell(6).GetString().Trim();
            var codUbi = row.Cell(7).GetString().Trim();
            var codCat = row.Cell(8).GetString().Trim();
            DateTime? fecha = null;
            if (!row.Cell(9).IsEmpty())
            {
                if (row.Cell(9).TryGetValue<DateTime>(out var fd)) fecha = fd.Date;
                else if (DateTime.TryParse(row.Cell(9).GetString(), out var fp)) fecha = fp.Date;
            }

            var suc = sucursales.FirstOrDefault(s => string.Equals(s.FcCodigo, codSuc, StringComparison.OrdinalIgnoreCase));
            if (suc == null)
            {
                errores.Add($"Fila {row.RowNumber()}: sucursal '{codSuc}' no encontrada");
                continue;
            }
            int? ubiId = null;
            if (!string.IsNullOrWhiteSpace(codUbi))
            {
                var ubi = ubicaciones.FirstOrDefault(u => string.Equals(u.FcCodigo, codUbi, StringComparison.OrdinalIgnoreCase) && u.FiSucursalId == suc.FiId);
                if (ubi == null)
                {
                    errores.Add($"Fila {row.RowNumber()}: ubicación '{codUbi}' no válida para la sucursal");
                    continue;
                }
                ubiId = ubi.FiId;
            }
            int? catId = null;
            if (!string.IsNullOrWhiteSpace(codCat))
            {
                var cat = categorias.FirstOrDefault(c => string.Equals(c.FcCodigo, codCat, StringComparison.OrdinalIgnoreCase));
                if (cat == null)
                {
                    errores.Add($"Fila {row.RowNumber()}: categoría '{codCat}' no encontrada");
                    continue;
                }
                catId = cat.FiId;
            }

            var resp = await _repo.ActivoGuardarAsync(0, codigo, nombre, marca, modelo, serie, null, suc.FiId, ubiId, catId, fecha, usuarioId, ct);
            if (resp.FbSucces) ok++;
            else errores.Add($"Fila {row.RowNumber()}: {resp.FcMensaje}");
        }

        return new RespuestaSp
        {
            FiCodigo = ok > 0 ? 200 : 400,
            FcMensaje = ok > 0
                ? $"Se importaron {ok} activo(s)" + (errores.Count > 0 ? $"; {errores.Count} con error" : "")
                : (errores.FirstOrDefault() ?? "No se importó ningún activo"),
            FbSucces = ok > 0,
            FjData = $"{{\"ok\":{ok},\"errores\":{errores.Count}}}"
        };
    }

    public byte[] PlantillaPresupuestoAnualExcel()
    {
        using var wb = new XLWorkbook();
        var ws = wb.Worksheets.Add("PresupuestoAnual");
        var headers = new[] { "Anio", "CodigoSucursal", "CodigoCategoria", "MontoAprobado" };
        for (var i = 0; i < headers.Length; i++) ws.Cell(1, i + 1).Value = headers[i];
        ws.Row(1).Style.Font.Bold = true;
        ws.Cell(2, 1).Value = DateTime.Now.Year;
        ws.Cell(2, 2).Value = "SPS_PRUEBA";
        ws.Cell(2, 3).Value = "ELECTRICO";
        ws.Cell(2, 4).Value = 150000.00;
        using var ms = new MemoryStream();
        wb.SaveAs(ms);
        return ms.ToArray();
    }

    public async Task<RespuestaSp> CargarPresupuestoAnualExcelAsync(IFormFile archivo, int usuarioId, CancellationToken ct = default)
    {
        if (archivo == null || archivo.Length == 0)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Debe seleccionar un archivo Excel", FbSucces = false };

        var sucursales = (await _repo.SucursalListarAsync(true, null, ct)).Datos;
        var categorias = (await _repo.CategoriaListarAsync(true, ct)).Datos;
        var existentes = (await _repo.PresupuestoAnualListarAsync(false, null, null, null, ct)).Datos;
        var ok = 0; var errores = new List<string>();

        await using var stream = archivo.OpenReadStream();
        using var wb = new XLWorkbook(stream);
        var ws = wb.Worksheets.First();
        var filas = ws.RangeUsed()?.RowsUsed().Skip(1) ?? Enumerable.Empty<IXLRangeRow>();

        foreach (var row in filas)
        {
            int anio;
            if (row.Cell(1).TryGetValue<int>(out var anioNum)) anio = anioNum;
            else if (!int.TryParse(row.Cell(1).GetString().Trim(), out anio))
            {
                errores.Add($"Fila {row.RowNumber()}: año inválido");
                continue;
            }

            var codSuc = row.Cell(2).GetString().Trim();
            var codCat = row.Cell(3).GetString().Trim();
            decimal monto;
            if (row.Cell(4).TryGetValue<decimal>(out var montoNum)) monto = montoNum;
            else if (!decimal.TryParse(row.Cell(4).GetString().Trim().Replace(',', '.'),
                System.Globalization.NumberStyles.Number,
                System.Globalization.CultureInfo.InvariantCulture, out monto))
            {
                errores.Add($"Fila {row.RowNumber()}: monto inválido");
                continue;
            }

            var suc = sucursales.FirstOrDefault(s => string.Equals(s.FcCodigo, codSuc, StringComparison.OrdinalIgnoreCase));
            if (suc == null)
            {
                errores.Add($"Fila {row.RowNumber()}: sucursal '{codSuc}' no encontrada");
                continue;
            }
            var cat = categorias.FirstOrDefault(c => string.Equals(c.FcCodigo, codCat, StringComparison.OrdinalIgnoreCase));
            if (cat == null)
            {
                errores.Add($"Fila {row.RowNumber()}: categoría '{codCat}' no encontrada");
                continue;
            }

            var existente = existentes.FirstOrDefault(e =>
                e.FiAnio == anio && e.FiSucursalId == suc.FiId && e.FiCategoriaId == cat.FiId);
            var id = existente?.FiId ?? 0;
            var resp = await _repo.PresupuestoAnualGuardarAsync(id, anio, suc.FiId, cat.FiId, monto, usuarioId, ct);
            if (resp.FbSucces)
            {
                ok++;
                if (existente != null) existente.FnMontoAprobado = monto;
                else
                {
                    var nuevoId = 0;
                    if (!string.IsNullOrWhiteSpace(resp.FjData))
                    {
                        try
                        {
                            using var doc = System.Text.Json.JsonDocument.Parse(resp.FjData);
                            if (doc.RootElement.TryGetProperty("presupuestoanual", out var el))
                                nuevoId = el.GetInt32();
                        }
                        catch { /* fjData opcional */ }
                    }
                    existentes.Add(new PresupuestoAnualModelo
                    {
                        FiId = nuevoId > 0 ? nuevoId : 0,
                        FiAnio = anio,
                        FiSucursalId = suc.FiId,
                        FiCategoriaId = cat.FiId,
                        FnMontoAprobado = monto,
                        FbActivo = true
                    });
                }
            }
            else errores.Add($"Fila {row.RowNumber()}: {resp.FcMensaje}");
        }

        return new RespuestaSp
        {
            FiCodigo = ok > 0 ? 200 : 400,
            FcMensaje = ok > 0
                ? $"Se importaron {ok} presupuesto(s)" + (errores.Count > 0 ? $"; {errores.Count} con error" : "")
                : (errores.FirstOrDefault() ?? "No se importó ningún presupuesto"),
            FbSucces = ok > 0,
            FjData = $"{{\"ok\":{ok},\"errores\":{errores.Count}}}"
        };
    }

    private static string? NullIfEmpty(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();
}
