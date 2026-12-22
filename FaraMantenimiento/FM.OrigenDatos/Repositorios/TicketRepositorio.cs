using System.Data;
using Dapper;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Sla;
using FM.OrigenDatos.Modelos.Tickets;
using MySqlConnector;

namespace FM.OrigenDatos.Repositorios;

public class TicketRepositorio
{
    private readonly IEjecutorSp _sp;
    private readonly IFabricaConexion _fabrica;

    public TicketRepositorio(IEjecutorSp sp, IFabricaConexion fabrica)
    {
        _sp = sp;
        _fabrica = fabrica;
    }

    // Callers: TicketServicio.CrearAsync. API: sp_ticket_crear (mig 122: p_fiEdificioId, prioridad/categoría opcionales).
    public Task<RespuestaSp> CrearAsync(
        int fiUsuarioId, int fiSucursalId, int? fiEdificioId, int? fiUbicacionId, string? fcUbicacionDetalle,
        int? fiActivoId, int? fiTipoId, int? fiCategoriaId, int? fiPrioridadId,
        string fcDescripcion, DateTime? fdFechaSugerida, CancellationToken ct = default, int? fiElementoId = null) =>
        _sp.EjecutarAsync("sp_ticket_crear", new
        {
            p_fiUsuarioId = fiUsuarioId,
            p_fiSucursalId = fiSucursalId,
            p_fiEdificioId = fiEdificioId,
            p_fiUbicacionId = fiUbicacionId,
            p_fcUbicacionDetalle = fcUbicacionDetalle,
            p_fiActivoId = fiActivoId,
            p_fiTipoMantenimientoId = fiTipoId,
            p_fiCategoriaId = fiCategoriaId,
            p_fiPrioridadId = fiPrioridadId,
            p_fcDescripcion = fcDescripcion,
            p_fdFechaSugerida = fdFechaSugerida,
            p_fiElementoId = fiElementoId // mig 170
        }, ct);

    /// <summary>fiMotivoEsperaId: motivo de espera (EN_ESPERA) o motivo de rechazo (RECHAZADO, mig 133).</summary>
    public Task<RespuestaSp> CambiarEstadoAsync(int fiTicketId, string fcEstadoCodigo, int? fiMotivoEsperaId, string? fcComentario, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_cambiar_estado", new
        {
            p_fiTicketId = fiTicketId,
            p_fcEstadoCodigo = fcEstadoCodigo,
            p_fiMotivoEsperaId = fiMotivoEsperaId,
            p_fcComentario = fcComentario,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    // Callers: TicketServicio.AsignarAsync. API: sp_ticket_asignar (+SAP). Schema: mig 92.
    // User: "se busca el proveedor SAP y se guarda código + nombre"
    public Task<RespuestaSp> AsignarAsync(int fiTicketId, string fcTipoResponsable, int? fiTecnicoId, int? fiProveedorId,
        string? fcProveedorSapCodigo, string? fcProveedorSapNombre, DateTime? fdFechaProgramada, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_asignar", new
        {
            p_fiTicketId = fiTicketId,
            p_fcTipoResponsable = fcTipoResponsable,
            p_fiTecnicoId = fiTecnicoId,
            p_fiProveedorId = fiProveedorId,
            p_fcProveedorSapCodigo = fcProveedorSapCodigo,
            p_fcProveedorSapNombre = fcProveedorSapNombre,
            p_fdFechaProgramada = fdFechaProgramada,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public Task<RespuestaSp> CambiarPrioridadAsync(int fiTicketId, int fiPrioridadId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_cambiar_prioridad", new { p_fiTicketId = fiTicketId, p_fiPrioridadId = fiPrioridadId, p_fiUsuarioId = fiUsuarioId }, ct);

    /// <summary>Categoría del ticket (mig 128); NULL = sin asignar.</summary>
    public Task<RespuestaSp> CambiarCategoriaAsync(int fiTicketId, int? fiCategoriaId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_cambiar_categoria", new { p_fiTicketId = fiTicketId, p_fiCategoriaId = fiCategoriaId, p_fiUsuarioId = fiUsuarioId }, ct);

    /// <summary>Categoría contable del ticket (mig 133); NULL = sin asignar.</summary>
    public Task<RespuestaSp> CambiarCategoriaContableAsync(int fiTicketId, int? fiCategoriaContableId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_cambiar_categoria_contable", new { p_fiTicketId = fiTicketId, p_fiCategoriaContableId = fiCategoriaContableId, p_fiUsuarioId = fiUsuarioId }, ct);

    /// <summary>Próximos trabajos programados (mig 133). fbTodos = 0: los del solicitante y de su sucursal.</summary>
    public Task<RespuestaSp<TicketProgramadoModelo>> ProgramadosListarAsync(int fiUsuarioId, bool fbTodos, int? fiSucursalId, int fiDias, int fiLimite, CancellationToken ct = default) =>
        _sp.EjecutarAsync<TicketProgramadoModelo>("sp_ticket_programados_listar", new
        {
            p_fiUsuarioId = fiUsuarioId,
            p_fbTodos = fbTodos ? 1 : 0,
            p_fiSucursalId = fiSucursalId,
            p_fiDias = fiDias,
            p_fiLimite = fiLimite
        }, ct);

    public Task<RespuestaSp> GuardarEjecucionAsync(
        int fiTicketId, DateTime? fdInicio, DateTime? fdFin, decimal? fnHoras,
        decimal? fnManoObra, decimal? fnProveedor, string? diagnostico, string? causa,
        string? trabajo, string? preventivas, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_ejecucion_guardar", new
        {
            p_fiTicketId = fiTicketId,
            p_fdFechaInicio = fdInicio,
            p_fdFechaFin = fdFin,
            p_fnHorasTrabajadas = fnHoras,
            p_fnCostoManoObra = fnManoObra,
            p_fnCostoProveedor = fnProveedor,
            p_fcDiagnostico = diagnostico,
            p_fcCausaRaiz = causa,
            p_fcTrabajoRealizado = trabajo,
            p_fcAccionesPreventivas = preventivas,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    // Callers: TicketServicio.GuardarMaterialAsync. API: sp_ticket_material_guardar (+fcCodigoSap). Schema: mig 91.
    // User: "se guarda código SAP + descripción + cantidad + costo unitario"
    public Task<RespuestaSp> GuardarMaterialAsync(int? fiId, int fiTicketId, string fcDescripcion, decimal fnCantidad, string? fcUnidad, decimal fnCostoUnitario, string? fcCodigoSap, string? fcBodega, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_material_guardar", new
        {
            p_fiId = fiId ?? 0,
            p_fiTicketId = fiTicketId,
            p_fcDescripcion = fcDescripcion,
            p_fnCantidad = fnCantidad,
            p_fcUnidad = fcUnidad,
            p_fnCostoUnitario = fnCostoUnitario,
            p_fcCodigoSap = fcCodigoSap,
            p_fcBodega = fcBodega,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    // Callers: TicketServicio.GuardarMaterialesLoteAsync. API: sp_ticket_material_guardar_lote (mig 120).
    // p_fjMateriales: JSON [{"c","d","q","u","p"}]; fcBodega queda NULL (Compras).
    public Task<RespuestaSp> GuardarMaterialesLoteAsync(int fiTicketId, string fjMateriales, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_material_guardar_lote", new
        {
            p_fiTicketId = fiTicketId,
            p_fjMateriales = fjMateriales,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public Task<RespuestaSp> EliminarMaterialAsync(int fiId, int fiUsuarioId, CancellationToken ct = default) =>
        EliminarMaterialAsync(fiId, 0, fiUsuarioId, ct);

    public Task<RespuestaSp> EliminarMaterialAsync(int fiId, int fiTicketId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_material_eliminar", new { p_fiId = fiId, p_fiTicketId = fiTicketId, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> GuardarEncuestaAsync(int fiTicketId, int fiCalificacion, bool fbConforme, string? fcComentario, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_encuesta_guardar", new
        {
            p_fiTicketId = fiTicketId,
            p_fiCalificacion = fiCalificacion,
            p_fbConforme = fbConforme ? 1 : 0,
            p_fcComentario = fcComentario,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    /// <summary>Borrado lógico (fbActivo = 0) por el solicitante en RECIBIDO (mig 167).</summary>
    public Task<RespuestaSp> EliminarAsync(int fiTicketId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_eliminar", new { p_fiTicketId = fiTicketId, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> AgregarComentarioAsync(int fiTicketId, string fcComentario, bool fbInterno, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_comentario_agregar", new
        {
            p_fiTicketId = fiTicketId,
            p_fcComentario = fcComentario,
            p_fbInterno = fbInterno ? 1 : 0,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public async Task<RespuestaSp<TicketListaModelo>> ListarAsync(object filtros, CancellationToken ct = default) =>
        await _sp.EjecutarAsync<TicketListaModelo>("sp_ticket_listar", filtros, ct);

    public async Task<TicketObtenerResultado> ObtenerAsync(int fiTicketId, CancellationToken ct = default)
    {
        await using var cn = (MySqlConnection)_fabrica.Crear();
        await cn.OpenAsync(ct);
        await using var multi = await cn.QueryMultipleAsync(new CommandDefinition(
            "sp_ticket_obtener", new { p_fiTicketId = fiTicketId }, commandType: CommandType.StoredProcedure, cancellationToken: ct));

        var cab = await multi.ReadSingleAsync<RespuestaSp>();
        var result = new TicketObtenerResultado { Cabecera = cab };
        if (!cab.FbSucces) return result;

        result.Ticket = (await multi.ReadAsync<TicketDetalleModelo>()).FirstOrDefault();
        if (!multi.IsConsumed) result.Historial = (await multi.ReadAsync<TicketEstadoHistorialModelo>()).AsList();
        if (!multi.IsConsumed) result.Materiales = (await multi.ReadAsync<TicketMaterialModelo>()).AsList();
        if (!multi.IsConsumed) result.Encuesta = (await multi.ReadAsync<TicketEncuestaModelo>()).FirstOrDefault();
        if (!multi.IsConsumed) result.Comentarios = (await multi.ReadAsync<TicketComentarioModelo>()).AsList();
        if (!multi.IsConsumed) result.Presupuestos = (await multi.ReadAsync<TicketPresupuestoModelo>()).AsList();
        if (!multi.IsConsumed) result.PresupuestoPasos = (await multi.ReadAsync<TicketPresupuestoPasoModelo>()).AsList();
        if (!multi.IsConsumed) result.PresupuestoNiveles = (await multi.ReadAsync<PresupuestoNivelModelo>()).AsList();
        return result;
    }

    public Task<RespuestaSp> SlaRevisarVencimientosAsync(DateTime ahora, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_sla_revisar_vencimientos", new { p_fdAhora = ahora }, ct);

    // Presupuesto del proveedor externo (mig 117).
    public Task<RespuestaSp> PresupuestoGuardarAsync(int fiTicketId, decimal fnMonto, string? fcDescripcion, int fiAdjuntoId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_presupuesto_guardar", new
        {
            p_fiTicketId = fiTicketId,
            p_fnMonto = fnMonto,
            p_fcDescripcion = fcDescripcion,
            p_fiAdjuntoId = fiAdjuntoId,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    /// <summary>fcAccion: APROBAR, RECHAZAR o ESCALAR (mig 118).</summary>
    public Task<RespuestaSp> PresupuestoDecidirAsync(int fiPresupuestoId, int fiTicketId, string fcAccion, string? fcComentario, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_presupuesto_decidir", new
        {
            p_fiPresupuestoId = fiPresupuestoId,
            p_fiTicketId = fiTicketId,
            p_fcAccion = fcAccion,
            p_fcComentario = fcComentario,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    /// <summary>Usuarios con correo que aprueban presupuestos en el nivel (mig 118/140: +fiUsuarioId).</summary>
    /// Callers: TicketServicio.AvisarAprobadoresPresupuestoAsync. API: sp_ticket_presupuesto_aprobadores_listar.
    public Task<RespuestaSp<FM.OrigenDatos.Modelos.Correo.CorreoDestinatarioModelo>> PresupuestoAprobadoresListarAsync(int fiNivel, CancellationToken ct = default) =>
        _sp.EjecutarAsync<FM.OrigenDatos.Modelos.Correo.CorreoDestinatarioModelo>("sp_ticket_presupuesto_aprobadores_listar",
            new { p_fiNivel = fiNivel }, ct);

    // Tokens de aprobación desde correo (mig 140). Callers: TicketServicio.
    // User: "enlace con token aleatorio seguro... de un solo uso, que vence... ligado al aprobador y al nivel".
    public Task<RespuestaSp> PresupuestoTokenCrearAsync(int fiPresupuestoId, int fiTicketId, int fiNivel, int fiUsuarioId,
        string fcTokenAprobar, string fcTokenRechazar, int fiCreadoPor, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_presupuesto_token_crear", new
        {
            p_fiPresupuestoId = fiPresupuestoId,
            p_fiTicketId = fiTicketId,
            p_fiNivel = fiNivel,
            p_fiUsuarioId = fiUsuarioId,
            p_fcTokenAprobar = fcTokenAprobar,
            p_fcTokenRechazar = fcTokenRechazar,
            p_fiCreadoPor = fiCreadoPor
        }, ct);

    public Task<RespuestaSp<PresupuestoTokenModelo>> PresupuestoTokenObtenerAsync(string fcToken, CancellationToken ct = default) =>
        _sp.EjecutarAsync<PresupuestoTokenModelo>("sp_presupuesto_token_obtener", new { p_fcToken = fcToken }, ct);

    public Task<RespuestaSp> PresupuestoTokenConsumirAsync(string fcToken, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_presupuesto_token_consumir", new { p_fcToken = fcToken, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> PresupuestoTokenInvalidarAsync(int fiPresupuestoId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_presupuesto_token_invalidar", new { p_fiPresupuestoId = fiPresupuestoId, p_fiUsuarioId = fiUsuarioId }, ct);

    // Materiales → Compras (mig 141). Callers: TicketServicio.EnviarMaterialesAComprasAsync / SubirAdjuntoAsync(COMPRA).
    // User: "Botón en el ticket Enviar a compras" / "Compras sube la orden de venta... queda registrada la fecha".
    public Task<RespuestaSp> ComprasMarcarEnvioAsync(int fiTicketId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_compras_marcar_envio", new { p_fiTicketId = fiTicketId, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> ComprasRevertirEnvioAsync(int fiTicketId, bool primero, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_compras_revertir_envio", new { p_fiTicketId = fiTicketId, p_fbPrimero = primero ? 1 : 0, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> ComprasAutorizarReenvioAsync(int fiTicketId, string? motivo, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_compras_autorizar_reenvio", new { p_fiTicketId = fiTicketId, p_fcMotivo = motivo, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp<TicketComprasEstadoModelo>> ComprasEstadoAsync(int fiTicketId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<TicketComprasEstadoModelo>("sp_ticket_compras_estado", new { p_fiTicketId = fiTicketId }, ct);

    public Task<RespuestaSp> ComprasMarcarOrdenAsync(int fiTicketId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_compras_marcar_orden", new { p_fiTicketId = fiTicketId, p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> SlaCierreAutomaticoAsync(DateTime ahora, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_cierre_automatico", new { p_fdAhora = ahora }, ct);

    public Task<RespuestaSp<SlaAlertaModelo>> SlaAlertasListarAsync(bool soloNoNotificadas, int limite, CancellationToken ct = default) =>
        _sp.EjecutarAsync<SlaAlertaModelo>("sp_sla_alertas_listar", new
        {
            p_fbSoloNoNotificadas = soloNoNotificadas ? 1 : 0,
            p_fiLimite = limite
        }, ct);

    public Task<RespuestaSp<SlaAlertaConteoModelo>> SlaAlertasContarAsync(bool soloNoNotificadas, CancellationToken ct = default) =>
        _sp.EjecutarAsync<SlaAlertaConteoModelo>("sp_sla_alertas_contar", new
        {
            p_fbSoloNoNotificadas = soloNoNotificadas ? 1 : 0
        }, ct);

    // Recordatorio diario de SLA vencido (migración 93).
    public Task<RespuestaSp<TicketRecordatorioSlaModelo>> RecordatorioSlaObtenerAsync(int fiTicketId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<TicketRecordatorioSlaModelo>("sp_ticket_recordatorio_sla_obtener", new { p_fiTicketId = fiTicketId }, ct);

    public Task<RespuestaSp> RecordatorioSlaCambiarAsync(int fiTicketId, bool sinRecordatorio, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_recordatorio_sla_cambiar", new
        {
            p_fiTicketId = fiTicketId,
            p_fbSinRecordatorio = sinRecordatorio ? 1 : 0,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    // Vistas de la pantalla Tickets (migración 99): el filtrado por vista y permiso está en el SP.
    public Task<RespuestaSp<TicketListaModelo>> ListarVistaAsync(object filtros, CancellationToken ct = default) =>
        _sp.EjecutarAsync<TicketListaModelo>("sp_ticket_listar_vista", filtros, ct);

    public Task<RespuestaSp<TicketVistaResumenModelo>> VistasResumenAsync(int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<TicketVistaResumenModelo>("sp_ticket_vistas_resumen", new { p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> PuedeVerAsync(int fiTicketId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_ticket_puede_ver", new { p_fiTicketId = fiTicketId, p_fiUsuarioId = fiUsuarioId }, ct);
}
