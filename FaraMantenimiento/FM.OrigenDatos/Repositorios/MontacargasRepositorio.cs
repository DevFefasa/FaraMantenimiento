using System.Data;
using System.Text.Json;
using Dapper;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Montacargas;
using FM.OrigenDatos.Modelos.Seguridad;
using MySqlConnector;

namespace FM.OrigenDatos.Repositorios;

// Callers: MontacargasServicio
// API: sp_montacargas_listar/obtener/guardar/activar/opcion_listar/registro_guardar/registro_ticket/registro_listar/registro_obtener (mig 107)
//      sp_montacargas_estado_listar/solicitud_crear/solicitud_listar/solicitud_obtener/solicitud_por_registro/solicitud_estado (mig 155)
// Mig 157: p_fiUsuarioId = SIEMPRE el usuario en sesión; el alcance (sucursal / propios) lo valida cada SP en la BD.
//      sp_montacargas_alcance / registro_acceso; sp_montacargas_usuario_roles/listar/obtener/guardar/activar/clave

public class MontacargasRepositorio
{
    private readonly IEjecutorSp _sp;
    private readonly IFabricaConexion _fabrica;

    public MontacargasRepositorio(IEjecutorSp sp, IFabricaConexion fabrica)
    {
        _sp = sp;
        _fabrica = fabrica;
    }

    public Task<RespuestaSp<MontacargasModelo>> ListarAsync(int? fiSucursalId, bool soloActivos, CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasModelo>("sp_montacargas_listar", new
        {
            p_fiSucursalId = fiSucursalId,
            p_fbSoloActivos = soloActivos ? 1 : 0
        }, ct);

    public Task<RespuestaSp<MontacargasModelo>> ObtenerAsync(int fiId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasModelo>("sp_montacargas_obtener", new { p_fiId = fiId }, ct);

    public Task<RespuestaSp> GuardarAsync(int? fiId, string fcCodigo, string fcNombre, int fiSucursalId, int? fiUbicacionId,
        int? fiActivoId, string? fcMarca, string? fcModelo, decimal fnHorometro, string? fcBodega, string? fcCombustible, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_guardar", new
        {
            p_fiId = fiId ?? 0,
            p_fcCodigo = fcCodigo,
            p_fcNombre = fcNombre,
            p_fiSucursalId = fiSucursalId,
            p_fiUbicacionId = fiUbicacionId,
            p_fiActivoId = fiActivoId,
            p_fcMarca = fcMarca,
            p_fcModelo = fcModelo,
            p_fcBodega = fcBodega,
            p_fcCombustible = fcCombustible,
            p_fnHorometro = fnHorometro,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public Task<RespuestaSp> ActivarAsync(int fiId, bool fbActivo, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_activar", new { p_fiId = fiId, p_fbActivo = fbActivo ? 1 : 0, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp<MontacargasSucursalModelo>> SucursalesAsync(CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasSucursalModelo>("sp_montacargas_sucursal_listar", null, ct);

    public async Task<MontacargasSucursalAdminResultado> SucursalesAdminAsync(CancellationToken ct = default)
    {
        await using var cn = (MySqlConnection)_fabrica.Crear();
        await cn.OpenAsync(ct);
        await using var multi = await cn.QueryMultipleAsync(new CommandDefinition(
            "sp_montacargas_sucursal_admin_listar", commandType: CommandType.StoredProcedure, cancellationToken: ct));
        var res = new MontacargasSucursalAdminResultado { Cabecera = await multi.ReadSingleAsync<RespuestaSp>() };
        if (!res.Cabecera.FbSucces) return res;
        res.Lista = (await multi.ReadAsync<MontacargasSucursalAdminModelo>()).AsList();
        if (!multi.IsConsumed) res.Disponibles = (await multi.ReadAsync<MontacargasSucursalAdminModelo>()).AsList();
        return res;
    }

    public Task<RespuestaSp> SucursalGuardarAsync(int fiSucursalId, string? fcNombre, int fiOrden, bool fbActivo, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_sucursal_guardar", new
        {
            p_fiSucursalId = fiSucursalId,
            p_fcNombre = fcNombre,
            p_fiOrden = fiOrden,
            p_fbActivo = fbActivo ? 1 : 0,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public Task<RespuestaSp<MontacargasOpcionModelo>> OpcionesAsync(CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasOpcionModelo>("sp_montacargas_opcion_listar", null, ct);

    public Task<RespuestaSp> RegistroGuardarAsync(MontacargasRegistroEntrada e, int fiUsuarioId, CancellationToken ct = default)
    {
        var detalle = JsonSerializer.Serialize(e.Respuestas.Select(kv => new { o = kv.Key, v = kv.Value }));
        return _sp.EjecutarAsync("sp_montacargas_registro_guardar", new
        {
            p_fiMontacargasId = e.FiMontacargasId,
            p_fcTipo = e.FcTipo,
            p_fcTurno = e.FcTurno,
            p_fnHorometro = e.FnHorometro,
            p_fcResultado = e.FcResultado,
            p_fbAnomalia = e.FbAnomalia is null ? (int?)null : e.FbAnomalia.Value ? 1 : 0,
            p_fcDescripcionFalla = e.FcDescripcionFalla,
            p_fcDetalleRuido = e.FcDetalleRuido,
            p_fcPuedeOperar = e.FcPuedeOperar,
            p_fnLibrasGas = e.FnLibrasGas,
            p_fbCondicionInsegura = e.FbCondicionInsegura is null ? (int?)null : e.FbCondicionInsegura.Value ? 1 : 0,
            p_fiMotivoTrasladoId = e.FiMotivoTrasladoId,
            p_fiSucursalOrigenId = e.FiSucursalOrigenId,
            p_fcAreaOrigen = e.FcAreaOrigen,
            p_fiSucursalDestinoId = e.FiSucursalDestinoId,
            p_fcAreaDestino = e.FcAreaDestino,
            p_fcResponsable = e.FcResponsable,
            p_fiCondicionId = e.FiCondicionId,
            p_fcAutoriza = e.FcAutoriza,
            p_fcObservaciones = e.FcObservaciones,
            p_fjDetalle = detalle,
            p_fiUsuarioId = fiUsuarioId
        }, ct);
    }

    public Task<RespuestaSp> RegistroTicketAsync(int fiRegistroId, int fiTicketId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_registro_ticket", new { p_fiId = fiRegistroId, p_fiTicketId = fiTicketId }, ct);

    // ================= Alcance (mig 157) =================

    /// <summary>Alcance del usuario en sesión (2.º result set: una fila). 401/403 si no tiene acceso al módulo.</summary>
    public Task<RespuestaSp<MontacargasAlcanceModelo>> AlcanceAsync(int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasAlcanceModelo>("sp_montacargas_alcance", new { p_fiUsuarioId = fiUsuarioId }, ct);

    /// <summary>200 si el usuario en sesión puede ver el registro (fotos); 404 si no existe o está fuera de su alcance.</summary>
    public Task<RespuestaSp> RegistroAccesoAsync(int fiRegistroId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_registro_acceso", new { p_fiRegistroId = fiRegistroId, p_fiUsuarioId = fiUsuarioId }, ct);

    /// <summary>fiUsuarioId = usuario en sesión (actor): el SP calcula el alcance. fiSucursalId es solo un filtro extra.</summary>
    public Task<RespuestaSp<MontacargasRegistroListaModelo>> RegistroListarAsync(DateTime? desde, DateTime? hasta, int? fiSucursalId,
        int? fiMontacargasId, string? fcTipo, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasRegistroListaModelo>("sp_montacargas_registro_listar", new
        {
            p_fdDesde = desde?.Date,
            p_fdHasta = hasta?.Date,
            p_fiSucursalId = fiSucursalId,
            p_fiMontacargasId = fiMontacargasId,
            p_fcTipo = fcTipo,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public async Task<MontacargasRegistroObtenerResultado> RegistroObtenerAsync(int fiId, int fiUsuarioId, CancellationToken ct = default)
    {
        await using var cn = (MySqlConnection)_fabrica.Crear();
        await cn.OpenAsync(ct);
        await using var multi = await cn.QueryMultipleAsync(new CommandDefinition(
            "sp_montacargas_registro_obtener", new { p_fiId = fiId, p_fiUsuarioId = fiUsuarioId },
            commandType: CommandType.StoredProcedure, cancellationToken: ct));

        var res = new MontacargasRegistroObtenerResultado { Cabecera = await multi.ReadSingleAsync<RespuestaSp>() };
        if (!res.Cabecera.FbSucces) return res;
        res.Registro = (await multi.ReadAsync<MontacargasRegistroModelo>()).FirstOrDefault();
        if (!multi.IsConsumed)
            res.Detalle = (await multi.ReadAsync<MontacargasRegistroDetalleModelo>()).AsList();
        return res;
    }

    // ================= Solicitudes (mig 155) =================

    public Task<RespuestaSp<MontacargasEstadoModelo>> EstadoListarAsync(CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasEstadoModelo>("sp_montacargas_estado_listar", null, ct);

    /// <summary>Crea la solicitud del registro (idempotente: si ya existe devuelve la misma, creada = 0).</summary>
    public Task<RespuestaSp> SolicitudCrearAsync(int fiRegistroId, string fcPrioridad, string fcMotivo, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_solicitud_crear", new
        {
            p_fiRegistroId = fiRegistroId,
            p_fcPrioridad = fcPrioridad,
            p_fcMotivo = fcMotivo,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    /// <summary>fiUsuarioId = usuario en sesión (actor): el SP calcula el alcance. fiSucursalId es solo un filtro extra.</summary>
    public Task<RespuestaSp<MontacargasSolicitudModelo>> SolicitudListarAsync(int? fiEstadoId, int? fiSucursalId, int? fiMontacargasId,
        DateTime? desde, DateTime? hasta, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasSolicitudModelo>("sp_montacargas_solicitud_listar", new
        {
            p_fiEstadoId = fiEstadoId,
            p_fiSucursalId = fiSucursalId,
            p_fiMontacargasId = fiMontacargasId,
            p_fdDesde = desde?.Date,
            p_fdHasta = hasta?.Date,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public async Task<MontacargasSolicitudObtenerResultado> SolicitudObtenerAsync(int fiId, int fiUsuarioId, CancellationToken ct = default)
    {
        await using var cn = (MySqlConnection)_fabrica.Crear();
        await cn.OpenAsync(ct);
        await using var multi = await cn.QueryMultipleAsync(new CommandDefinition(
            "sp_montacargas_solicitud_obtener", new { p_fiId = fiId, p_fiUsuarioId = fiUsuarioId },
            commandType: CommandType.StoredProcedure, cancellationToken: ct));

        var res = new MontacargasSolicitudObtenerResultado { Cabecera = await multi.ReadSingleAsync<RespuestaSp>() };
        if (!res.Cabecera.FbSucces) return res;
        res.Solicitud = (await multi.ReadAsync<MontacargasSolicitudModelo>()).FirstOrDefault();
        if (!multi.IsConsumed)
            res.Bitacora = (await multi.ReadAsync<MontacargasSolicitudBitacoraModelo>()).AsList();
        return res;
    }

    public Task<RespuestaSp<MontacargasSolicitudModelo>> SolicitudPorRegistroAsync(int fiRegistroId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<MontacargasSolicitudModelo>("sp_montacargas_solicitud_por_registro",
            new { p_fiRegistroId = fiRegistroId, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> SolicitudEstadoAsync(int fiId, string fcEstado, string? fcComentario, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_solicitud_estado", new
        {
            p_fiId = fiId,
            p_fcEstado = fcEstado,
            p_fcComentario = fcComentario,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    // ================= Usuarios del módulo (mig 157) =================
    // p_fiUsuarioId = actor. El SP verifica MONTACARGAS_USUARIOS (o ADMIN) y que el rol actual del usuario sea del módulo.
    // Ningún método devuelve el hash de la clave.

    public Task<RespuestaSp<RolModelo>> UsuarioRolesAsync(int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<RolModelo>("sp_montacargas_usuario_roles", new { p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp<UsuarioModelo>> UsuarioListarAsync(int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<UsuarioModelo>("sp_montacargas_usuario_listar", new { p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp<UsuarioModelo>> UsuarioObtenerAsync(int fiId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<UsuarioModelo>("sp_montacargas_usuario_obtener", new { p_fiId = fiId, p_fiUsuarioId = fiUsuarioId }, ct);

    /// <summary>fiId null/0 = nuevo (fcClaveHash obligatorio); al editar el SP ignora la clave.</summary>
    public Task<RespuestaSp> UsuarioGuardarAsync(int? fiId, string fcUsuario, string? fcActiveDirectory, string fcNombre, string? fcCorreo,
        string? fcTelefono, int fiRolId, int? fiSucursalId, string? fcClaveHash, string? fcIp, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_usuario_guardar", new
        {
            p_fiId = fiId ?? 0,
            p_fcUsuario = fcUsuario,
            p_fcActiveDirectory = fcActiveDirectory,
            p_fcNombre = fcNombre,
            p_fcCorreo = fcCorreo,
            p_fcTelefono = fcTelefono,
            p_fiRolId = fiRolId,
            p_fiSucursalId = fiSucursalId,
            p_fcClaveHash = fcClaveHash,
            p_fcIp = fcIp,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public Task<RespuestaSp> UsuarioActivarAsync(int fiId, bool fbActivo, string? fcIp, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_usuario_activar", new
        {
            p_fiId = fiId,
            p_fbActivo = fbActivo ? 1 : 0,
            p_fcIp = fcIp,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    /// <summary>Restablece la clave (hash ya calculado). Deja fbDebeCambiarClave = 1.</summary>
    public Task<RespuestaSp> UsuarioClaveAsync(int fiId, string fcClaveHash, string? fcIp, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_montacargas_usuario_clave", new
        {
            p_fiId = fiId,
            p_fcClaveHash = fcClaveHash,
            p_fcIp = fcIp,
            p_fiUsuarioId = fiUsuarioId
        }, ct);
}
