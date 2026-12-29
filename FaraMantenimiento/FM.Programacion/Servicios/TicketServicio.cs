using System.Security.Cryptography;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Adjunto;
using FM.OrigenDatos.Modelos.Tickets;
using FM.OrigenDatos.Repositorios;
using FM.Programacion.Constantes;
using FM.Programacion.Opciones;
using FM.Programacion.Servicios.Correo;
using FM.Programacion.Servicios.Tickets;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Options;

namespace FM.Programacion.Servicios;

/// <summary>
/// Callers: TicketsController (Detalle, DecidirPresupuesto, ConfirmarPresupuesto, EnviarACompras).
/// API: sp_presupuesto_token_*, sp_ticket_compras_*, DecidirPresupuesto.
/// Schema: presupuestotoken, ticket.fdEnvioCompras/fdOrdenCompra (mig 140-143).
/// User: "Punto 18: aprobar o rechazar cotizaciones... desde el correo" / "Punto 17: lista de materiales a compras".
/// </summary>
public class TicketServicio
{
    public const string ClaveCorreoCompras = "CORREO_COMPRAS";

    private readonly TicketRepositorio _tickets;
    private readonly AdjuntoServicio _adjuntos;
    private readonly SeguridadServicio _seguridad;
    private readonly AdjuntosOptions _optAdjuntos;
    private readonly CorreoServicio _correos;
    private readonly CatalogoServicio _catalogos;
    private readonly ExportacionServicio _exportacion;
    private readonly SmtpOptions _smtp;
    private readonly INotificadorTickets? _notificador;

    public TicketServicio(TicketRepositorio tickets, AdjuntoServicio adjuntos, SeguridadServicio seguridad,
        IOptions<AdjuntosOptions> optAdjuntos, CorreoServicio correos, CatalogoServicio catalogos,
        ExportacionServicio exportacion, IOptions<SmtpOptions> smtp, INotificadorTickets? notificador = null)
    {
        _notificador = notificador;
        _tickets = tickets;
        _adjuntos = adjuntos;
        _seguridad = seguridad;
        _optAdjuntos = optAdjuntos.Value;
        _correos = correos;
        _catalogos = catalogos;
        _exportacion = exportacion;
        _smtp = smtp.Value;
    }

    private static RespuestaSp Prohibido(string mensaje) => new() { FiCodigo = 403, FcMensaje = mensaje, FbSucces = false };

    /// <summary>Avisa en tiempo real (SignalR) que el ticket cambió, solo si la operación tuvo éxito.</summary>
    private async Task<T> NotificarAsync<T>(T resp, int fiTicketId) where T : RespuestaSp
    {
        if (resp.FbSucces && fiTicketId > 0 && _notificador != null)
            await _notificador.TicketCambiadoAsync(fiTicketId);
        return resp;
    }

    /// <summary>
    /// ¿Puede ver tickets de otros? Se decide por los permisos vigentes en BD (no por el nombre del rol):
    /// un rol sin TICKET_TODOS/BANDEJA/APROBACION solo ve los suyos.
    /// </summary>
    public async Task<bool> PuedeVerTodosAsync(int fiUsuarioId, CancellationToken ct = default)
    {
        if (fiUsuarioId <= 0) return false;
        var sesion = await _seguridad.ObtenerSesionVigenteAsync(fiUsuarioId, ct);
        if (sesion == null) return false;
        if (EsAdmin(sesion.FcRolCodigo)) return true;
        return Pantallas.GestionTickets.Any(p => sesion.Permisos.Contains(p, StringComparer.OrdinalIgnoreCase));
    }

    private static bool EsAdmin(string? rol) => string.Equals(rol, Roles.Admin, StringComparison.OrdinalIgnoreCase);
    private static bool EsMant(string? rol) => string.Equals(rol, Roles.Mantenimiento, StringComparison.OrdinalIgnoreCase) || EsAdmin(rol);
    private static bool EsJefatura(string? rol) => string.Equals(rol, Roles.Jefatura, StringComparison.OrdinalIgnoreCase) || EsAdmin(rol);

    /// <summary>Pestañas de la pantalla Tickets disponibles para el usuario, con abiertos por pestaña.</summary>
    public async Task<List<TicketVistaResumenModelo>> VistasAsync(int fiUsuarioId, CancellationToken ct = default)
    {
        var resp = await _tickets.VistasResumenAsync(fiUsuarioId, ct);
        return resp.FbSucces ? resp.Datos.ToList() : new List<TicketVistaResumenModelo>();
    }

    /// <summary>
    /// Listado de una vista (creados, asignados, equipo, aprobar, atender, todos).
    /// El SP filtra por vista y valida el permiso (403 si no lo tiene).
    /// </summary>
    public async Task<RespuestaSp<TicketListaModelo>> ListarAsync(string vista, TicketFiltro filtro, int fiUsuarioId, CancellationToken ct = default)
    {
        var param = new
        {
            p_fcVista = vista,
            p_fiUsuarioId = fiUsuarioId,
            p_fiEstadoId = filtro.FiEstadoId,
            p_fcEstadoCodigo = filtro.FcEstadoCodigo,
            p_fiSucursalId = filtro.FiSucursalId,
            p_fiPrioridadId = filtro.FiPrioridadId,
            p_fiTipoMantenimientoId = filtro.FiTipoMantenimientoId,
            p_fiCategoriaId = filtro.FiCategoriaId,
            p_fcTipoResponsable = filtro.FcTipoResponsable,
            p_fiTecnicoId = filtro.FiTecnicoId,
            p_fiProveedorId = filtro.FiProveedorId,
            p_fdDesde = filtro.FdDesde,
            p_fdHasta = filtro.FdHasta,
            p_fcTexto = filtro.FcTexto,
            p_fbSoloAbiertos = filtro.FbSoloAbiertos ? 1 : 0,
            p_fiPagina = filtro.FiPagina,
            p_fiTamano = filtro.FiTamano
        };
        return await _tickets.ListarVistaAsync(param, ct);
    }

    /// <summary>
    /// Todas las filas que cumplen el filtro (para exportar). El SP pagina hasta 200,
    /// así que se recorren páginas hasta un tope de seguridad.
    /// </summary>
    public async Task<(RespuestaSp Cabecera, List<TicketListaModelo> Filas)> ListarParaExportarAsync(
        string vista, TicketFiltro filtro, int fiUsuarioId, int maxFilas = 10_000, CancellationToken ct = default)
    {
        const int tam = 200;
        var filas = new List<TicketListaModelo>();
        RespuestaSp cab = new() { FiCodigo = 200, FcMensaje = "OK", FbSucces = true };
        for (var pagina = 1; filas.Count < maxFilas; pagina++)
        {
            filtro.FiPagina = pagina;
            filtro.FiTamano = tam;
            var resp = await ListarAsync(vista, filtro, fiUsuarioId, ct);
            if (!resp.FbSucces) return (resp, filas);
            var lote = resp.Datos.ToList();
            filas.AddRange(lote);
            if (lote.Count < tam) break;
        }
        if (filas.Count > maxFilas) filas = filas.Take(maxFilas).ToList();
        return (cab, filas);
    }

    /// <summary>Detalle y acciones. <paramref name="permisos"/> (AppAccess.Permisos) habilita materiales y presupuesto (mig 172);
    /// sin él esas acciones quedan en false, salvo para ADMIN.</summary>
    public async Task<(TicketObtenerResultado Detalle, TicketAccionesDisponibles Acciones)> ObtenerAsync(int fiTicketId, int fiUsuarioId, string? rolCodigo, CancellationToken ct = default,
        IReadOnlyCollection<string>? permisos = null)
    {
        var det = await _tickets.ObtenerAsync(fiTicketId, ct);
        var acciones = new TicketAccionesDisponibles();
        if (!det.Cabecera.FbSucces || det.Ticket == null) return (det, acciones);

        var t = det.Ticket;
        // Visibilidad (fn_ticket_puede_ver): permisos de bandeja/aprobación/todos, ADMIN, solicitante,
        // técnico ligado al usuario o solicitante subordinado (usuario.fiJefeId).
        var puede = await _tickets.PuedeVerAsync(fiTicketId, fiUsuarioId, ct);
        if (!puede.FbSucces)
        {
            det.Cabecera = puede.FiCodigo == 404 ? puede : Prohibido("No tiene permiso para ver este ticket");
            det.Ticket = null;
            return (det, acciones);
        }
        var verTodos = await PuedeVerTodosAsync(fiUsuarioId, ct);

        // Comentarios internos: solo para el personal (quien ve tickets de otros).
        if (!verTodos)
            det.Comentarios = det.Comentarios.Where(c => !c.FbInterno).ToList();

        acciones = CalcularAcciones(t, fiUsuarioId, rolCodigo, permisos, det.Presupuestos, det.PresupuestoNiveles);
        if (t.FdEnvioCompras.HasValue)
        {
            // Mig 162: un solo envío a Compras; para repetirlo, un jefe lo autoriza.
            acciones.ComprasEstado = (await _tickets.ComprasEstadoAsync(fiTicketId, ct)).Datos.FirstOrDefault();
            if (acciones.PuedeEnviarCompras && acciones.ComprasEstado?.FbReenvioCompras != true)
            {
                acciones.PuedeEnviarCompras = false;
                acciones.ComprasBloqueado = true;
            }
            var abierto = t.FcEstadoCodigo is EstadosTicket.Asignado or EstadosTicket.EnProceso or EstadosTicket.EnEspera;
            acciones.PuedeAutorizarReenvioCompras = abierto && acciones.ComprasEstado?.FbReenvioCompras != true
                && (EsJefatura(rolCodigo) || string.Equals(rolCodigo, Roles.Gerencia, StringComparison.OrdinalIgnoreCase));
        }
        return (det, acciones);
    }

    /// <summary>Presupuestos que corresponden al proveedor asignado ahora (si se reasignó, los del anterior no cuentan).</summary>
    private static List<TicketPresupuestoModelo> PresupuestosDelProveedorActual(TicketDetalleModelo t, IEnumerable<TicketPresupuestoModelo>? presupuestos)
    {
        if (presupuestos == null || t.FcTipoResponsable != "PROVEEDOR") return new List<TicketPresupuestoModelo>();
        var cod = (t.FcProveedorSapCodigo ?? "").Trim();
        var nom = (t.FcProveedorSapNombre ?? "").Trim();
        return presupuestos.Where(p => cod.Length > 0
                ? string.Equals((p.FcProveedorCodigo ?? "").Trim(), cod, StringComparison.OrdinalIgnoreCase)
                : string.Equals((p.FcProveedorNombre ?? "").Trim(), nom, StringComparison.OrdinalIgnoreCase))
            .ToList();
    }

    public TicketAccionesDisponibles CalcularAcciones(TicketDetalleModelo t, int fiUsuarioId, string? rol, IReadOnlyCollection<string>? permisos,
        IEnumerable<TicketPresupuestoModelo>? presupuestos = null, IReadOnlyList<PresupuestoNivelModelo>? niveles = null)
    {
        var a = new TicketAccionesDisponibles();
        var est = t.FcEstadoCodigo ?? "";
        var esDueño = t.FiSolicitanteId == fiUsuarioId;
        var mant = EsMant(rol);
        var jef = EsJefatura(rol);
        var admin = EsAdmin(rol);
        bool Tiene(string pantalla) => admin || (permisos?.Contains(pantalla, StringComparer.OrdinalIgnoreCase) ?? false);

        a.PuedeComentar = true;
        a.PuedeEliminar = esDueño && est == EstadosTicket.Recibido;
        a.PuedeAdjuntos = mant || jef || admin || (esDueño && est is EstadosTicket.Recibido or EstadosTicket.EnEvaluacion or EstadosTicket.Asignado or EstadosTicket.EnProceso);

        if (est == EstadosTicket.Recibido && (mant || jef || admin)) a.PuedeEvaluar = true;
        if (est == EstadosTicket.EnEvaluacion && (jef || admin)) { a.PuedeAprobar = true; a.PuedeRechazar = true; a.PuedeCambiarPrioridad = true; }
        // Mig 122/125: el ticket nace sin prioridad; Mantenimiento la establece al evaluar (RECIBIDO / EN_EVALUACION).
        if ((est is EstadosTicket.Recibido or EstadosTicket.EnEvaluacion) && (mant || jef || admin)) a.PuedeCambiarPrioridad = true;
        if ((est is EstadosTicket.Aprobado or EstadosTicket.Asignado or EstadosTicket.EnProceso) && (mant || jef || admin))
        {
            a.PuedeAsignar = true;
            a.PuedeCambiarPrioridad = jef || admin || mant;
        }
        // Emergencia nace en ASIGNADO sin responsable: no se inicia hasta asignarlo.
        if (est == EstadosTicket.Asignado && (mant || admin) && !string.IsNullOrWhiteSpace(t.FcTipoResponsable)) a.PuedeIniciar = true;
        if (est == EstadosTicket.EnProceso && (mant || admin))
        {
            a.PuedePonerEspera = true;
            a.PuedeResolver = true;
            a.PuedeEjecucion = true;
        }
        if (est == EstadosTicket.EnEspera && (mant || admin))
        {
            a.PuedeSalirEspera = true;
            a.PuedeEjecucion = true;
        }
        if (est == EstadosTicket.Resuelto && esDueño) a.PuedeEncuesta = true;
        if (est == EstadosTicket.Validado && (mant || jef || admin)) a.PuedeCerrar = true;
        // La ejecución (inicio/fin, horas, diagnóstico...) solo se registra después de "Iniciar trabajo" (EN_PROCESO / EN_ESPERA).
        // En ASIGNADO se permiten materiales para ir preparando lo que se va a usar.
        // Mig 172: depende del permiso TICKET_MATERIALES del rol, no del código del rol.
        if (est is EstadosTicket.Asignado or EstadosTicket.EnProceso or EstadosTicket.EnEspera)
            a.PuedeMateriales = Tiene(Pantallas.TicketMateriales);

        // Presupuesto (petición 2026-11-18): con proveedor externo no se inicia sin presupuesto aprobado por jefatura.
        if (t.FcTipoResponsable == "PROVEEDOR")
        {
            var propios = PresupuestosDelProveedorActual(t, presupuestos);
            var pendiente = propios.FirstOrDefault(p => p.FcEstado == EstadosPresupuesto.Pendiente);
            var aprobado = propios.FirstOrDefault(p => p.FcEstado == EstadosPresupuesto.Aprobado); // vienen del más nuevo al más viejo
            a.PresupuestoRequerido = true;
            a.PresupuestoAprobadoMonto = aprobado?.FnMonto;
            a.FaltaPresupuestoAprobado = aprobado == null;
            if (a.FaltaPresupuestoAprobado) a.PuedeIniciar = false;
            a.PresupuestoPendienteId = pendiente?.FiId;
            a.PuedePresupuesto = Tiene(Pantallas.TicketPresupuesto) && pendiente == null
                                 && est is EstadosTicket.Asignado or EstadosTicket.EnProceso or EstadosTicket.EnEspera;
            // Aprobación escalonada (mig 118): decide quien aprueba el nivel actual (rol o usuario configurado en BD).
            if (pendiente != null && niveles != null)
            {
                var actual = pendiente.FiNivelActual ?? 0;
                var nivel = niveles.FirstOrDefault(n => n.FiNivel == actual)
                            ?? niveles.Where(n => n.FiNivel > actual).OrderBy(n => n.FiNivel).FirstOrDefault()
                            ?? niveles.OrderBy(n => n.FiNivel).LastOrDefault();
                if (nivel != null)
                {
                    var siguiente = niveles.Where(n => n.FiNivel > nivel.FiNivel).OrderBy(n => n.FiNivel).FirstOrDefault();
                    a.PresupuestoNivelActualNombre = nivel.FcNombre;
                    a.PresupuestoLimiteNivel = nivel.FbUltimo ? null : nivel.FnMontoLimite;
                    a.PresupuestoExcedeLimite = a.PresupuestoLimiteNivel.HasValue && pendiente.FnMonto > a.PresupuestoLimiteNivel.Value;
                    a.PresupuestoSiguienteNivelNombre = siguiente?.FcNombre;
                    // ADMIN decide en cualquier nivel (mig 119) y aprueba cualquier monto, sin límite (mig 124).
                    a.PresupuestoDecideComoAdmin = admin && !EsAprobadorNivel(nivel, fiUsuarioId, rol);
                    a.PuedeDecidirPresupuesto = admin || EsAprobadorNivel(nivel, fiUsuarioId, rol);
                    a.PuedeAprobarPresupuesto = a.PuedeDecidirPresupuesto && (admin || !a.PresupuestoExcedeLimite);
                    a.PuedeEscalarPresupuesto = a.PuedeDecidirPresupuesto && siguiente != null;
                }
                else a.PuedeDecidirPresupuesto = false;
            }
            else a.PuedeDecidirPresupuesto = false;
        }

        // Materiales → Compras (mig 141): enviar lista / subir orden.
        if (a.PuedeMateriales)
        {
            a.PuedeEnviarCompras = true;
            a.PuedeSubirOrdenCompra = true;
        }
        else if ((mant || admin || jef) && t.FdEnvioCompras.HasValue)
            a.PuedeSubirOrdenCompra = true;

        return a;
    }

    private static bool EsAprobadorNivel(PresupuestoNivelModelo n, int fiUsuarioId, string? rol) =>
        (n.FiUsuarioId.HasValue && n.FiUsuarioId.Value == fiUsuarioId)
        || (!string.IsNullOrWhiteSpace(n.FcRolCodigo) && string.Equals(n.FcRolCodigo, rol, StringComparison.OrdinalIgnoreCase));

    // Callers: TicketsController.Crear, MontacargasServicio. Schema: sp_ticket_crear (mig 122).
    // User: quitar prioridad/tipo del formulario; CORRECTIVO; categoría opcional; edificio 3 niveles.
    public async Task<RespuestaSp> CrearAsync(
        int fiUsuarioId, int fiSucursalId, int? fiUbicacionId, string? fcUbicacionDetalle,
        int? fiActivoId, int fiTipoId, int? fiCategoriaId, int? fiPrioridadId,
        string fcDescripcion, DateTime? fdFechaSugerida, CancellationToken ct = default,
        int? fiEdificioId = null, int? fiElementoId = null)
    {
        var resp = await _tickets.CrearAsync(fiUsuarioId, fiSucursalId, fiEdificioId, fiUbicacionId, fcUbicacionDetalle,
            fiActivoId, fiTipoId, fiCategoriaId, fiPrioridadId, fcDescripcion, fdFechaSugerida, ct, fiElementoId);
        // Correos después del SP exitoso; EncolarXxx no lanza (registra en log). Sin ct: el ticket ya existe.
        if (resp.FbSucces && IdDe(resp.FjData, "ticket") is int id and > 0)
        {
            await _correos.EncolarTicketCreadoAsync(id, fiUsuarioId);
            await NotificarAsync(resp, id);
        }
        return resp;
    }

    private static int? IdDe(string? fjData, string clave)
    {
        if (string.IsNullOrWhiteSpace(fjData)) return null;
        try
        {
            using var doc = System.Text.Json.JsonDocument.Parse(fjData);
            if (!doc.RootElement.TryGetProperty(clave, out var el)) return null;
            if (el.ValueKind == System.Text.Json.JsonValueKind.Number && el.TryGetInt32(out var n)) return n;
            if (el.ValueKind == System.Text.Json.JsonValueKind.String && int.TryParse(el.GetString(), out var s)) return s;
        }
        catch (System.Text.Json.JsonException) { }
        return null;
    }

    public async Task<RespuestaSp> CambiarEstadoAsync(int fiTicketId, string fcEstado, int? fiMotivo, string? comentario, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;

        var est = fcEstado.ToUpperInvariant();
        var ok = est switch
        {
            EstadosTicket.EnEvaluacion => acciones.PuedeEvaluar,
            EstadosTicket.Aprobado => acciones.PuedeAprobar,
            EstadosTicket.Rechazado => acciones.PuedeRechazar,
            EstadosTicket.EnProceso when det.Ticket.FcEstadoCodigo == EstadosTicket.Asignado => acciones.PuedeIniciar,
            EstadosTicket.EnProceso when det.Ticket.FcEstadoCodigo == EstadosTicket.EnEspera => acciones.PuedeSalirEspera,
            EstadosTicket.EnEspera => acciones.PuedePonerEspera,
            EstadosTicket.Resuelto => acciones.PuedeResolver,
            EstadosTicket.Cerrado => acciones.PuedeCerrar,
            _ => EsAdmin(rol)
        };
        if (!ok) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para esta transición", FbSucces = false };
        // Reunión 2026-11-20: Mantenimiento clasifica al evaluar; sin prioridad no hay SLA, así que no se aprueba.
        if (est == EstadosTicket.Aprobado && !det.Ticket.FiPrioridadId.HasValue)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Establezca la prioridad del ticket antes de aprobarlo (botón \"Establecer prioridad\")", FbSucces = false };
        // Mig 133: tampoco se inicia el trabajo sin prioridad (emergencias y tipos sin aprobación incluidos).
        if (est == EstadosTicket.EnProceso && det.Ticket.FcEstadoCodigo == EstadosTicket.Asignado && !det.Ticket.FiPrioridadId.HasValue)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Establezca la prioridad del ticket antes de iniciar el trabajo (botón \"Establecer prioridad\")", FbSucces = false };
        // Mig 133: al rechazar, el motivo del catálogo es obligatorio (el comentario es opcional).
        if (est == EstadosTicket.Rechazado && fiMotivo is not > 0)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Seleccione el motivo del rechazo", FbSucces = false };
        // Reunión 2026-11-16: si lo atendió un proveedor externo, debe quedar su documento (informe/factura) antes de resolver.
        if (est == EstadosTicket.Resuelto && det.Ticket.FcTipoResponsable == "PROVEEDOR")
        {
            var docs = await _adjuntos.ListarAsync(AdjuntoServicio.EntidadTicket, fiTicketId, "DESPUES", ct);
            if (!docs.FbSucces || docs.Datos.Count == 0)
                return new RespuestaSp { FiCodigo = 400, FcMensaje = "Suba el documento del proveedor (informe o factura) en Adjuntos, etapa \"Después\", antes de marcar resuelto", FbSucces = false };
        }
        var resp = await _tickets.CambiarEstadoAsync(fiTicketId, est, fiMotivo, comentario, fiUsuarioId, ct);
        if (resp.FbSucces)
            await _correos.EncolarCambioEstadoAsync(fiTicketId, est, comentario, fiUsuarioId);
        return await NotificarAsync(resp, fiTicketId);
    }

    // Callers: TicketsController.Asignar. API: Asignar con proveedor SAP. Schema: mig 92.
    // User: "en la asignación a proveedor externo se busca el proveedor SAP y se guarda código + nombre"
    public async Task<RespuestaSp> AsignarAsync(int fiTicketId, string tipo, int? tecnicoId, int? proveedorId,
        string? proveedorSapCodigo, string? proveedorSapNombre, DateTime? programada, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces) return det.Cabecera;
        if (!acciones.PuedeAsignar) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para asignar", FbSucces = false };
        // Mig 133: sin prioridad no hay SLA; no se asigna.
        if (det.Ticket != null && !det.Ticket.FiPrioridadId.HasValue)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Establezca la prioridad del ticket antes de asignarlo (botón \"Establecer prioridad\")", FbSucces = false };
        // Responsable anterior (antes de reasignar) para avisarle que ya no atiende el ticket.
        var anteriores = await _correos.ResponsablesActualesAsync(fiTicketId);
        var resp = await _tickets.AsignarAsync(fiTicketId, tipo, tecnicoId, proveedorId, proveedorSapCodigo, proveedorSapNombre, programada, fiUsuarioId, ct);
        if (resp.FbSucces)
        {
            // Mig 133: si cambió el responsable (o es la primera asignación) va el correo de asignación, que ya trae la
            // fecha programada. Si el responsable es el mismo y solo cambió la fecha, se avisa la (re)programación.
            var cambioResponsable = BoolDe(resp.FjData, "cambioResponsable") ?? true;
            var primera = BoolDe(resp.FjData, "primeraAsignacion") ?? false;
            var programacion = TextoDe(resp.FjData, "programacion");
            if (cambioResponsable || primera)
            {
                await _correos.EncolarTicketAsignadoAsync(fiTicketId, fiUsuarioId);
                await _correos.EncolarResponsableRetiradoAsync(fiTicketId, anteriores, fiUsuarioId);
            }
            else if (programacion is "PROGRAMADA" or "REPROGRAMADA" or "QUITADA")
            {
                var anterior = DateTime.TryParse(TextoDe(resp.FjData, "fechaProgramadaAnterior"), out var fa)
                    ? fa.ToString("dd/MM/yyyy HH:mm") : null;
                await _correos.EncolarProgramacionAsync(fiTicketId, programacion != "PROGRAMADA", anterior, fiUsuarioId);
            }
        }
        return await NotificarAsync(resp, fiTicketId);
    }

    /// <summary>Mantenimiento, Jefatura y ADMIN ven todos los trabajos programados (mig 133).</summary>
    public static bool VeTodosLosProgramados(string? rol) => EsMant(rol) || EsJefatura(rol);

    private static string? TextoDe(string? fjData, string clave)
    {
        if (string.IsNullOrWhiteSpace(fjData)) return null;
        try
        {
            using var doc = System.Text.Json.JsonDocument.Parse(fjData);
            return doc.RootElement.TryGetProperty(clave, out var el) && el.ValueKind == System.Text.Json.JsonValueKind.String ? el.GetString() : null;
        }
        catch (System.Text.Json.JsonException) { return null; }
    }

    private static bool? BoolDe(string? fjData, string clave)
    {
        if (string.IsNullOrWhiteSpace(fjData)) return null;
        try
        {
            using var doc = System.Text.Json.JsonDocument.Parse(fjData);
            if (!doc.RootElement.TryGetProperty(clave, out var el)) return null;
            return el.ValueKind switch
            {
                System.Text.Json.JsonValueKind.True => true,
                System.Text.Json.JsonValueKind.False => false,
                _ => null
            };
        }
        catch (System.Text.Json.JsonException) { return null; }
    }

    /// <summary>
    /// Próximos trabajos programados (mig 133) para Inicio, Dashboard y la campana. Mantenimiento, Jefatura y ADMIN
    /// (o quien ve todos/bandeja) ven todos; el solicitante, los suyos y los de su sucursal.
    /// </summary>
    public async Task<List<TicketProgramadoModelo>> ProgramadosAsync(int fiUsuarioId, string? rol, bool verTodos, int? fiSucursalId,
        int dias = 30, int limite = 10, CancellationToken ct = default)
    {
        var todos = verTodos || VeTodosLosProgramados(rol);
        var r = await _tickets.ProgramadosListarAsync(fiUsuarioId, todos, fiSucursalId, dias, limite, ct);
        return r.FbSucces ? r.Datos.ToList() : new List<TicketProgramadoModelo>();
    }

    public async Task<RespuestaSp> CambiarPrioridadAsync(int fiTicketId, int fiPrioridadId, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces) return det.Cabecera;
        if (!acciones.PuedeCambiarPrioridad) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para cambiar la prioridad", FbSucces = false };
        return await NotificarAsync(await _tickets.CambiarPrioridadAsync(fiTicketId, fiPrioridadId, fiUsuarioId, ct), fiTicketId);
    }

    /// <summary>
    /// Clasificación al evaluar (reunión 2026-11-20): prioridad (obligatoria si el ticket no tiene) y categoría
    /// (opcional, corregible). Solo se llama a cada SP si el valor cambió.
    /// </summary>
    public async Task<RespuestaSp> ClasificarAsync(int fiTicketId, int? fiPrioridadId, int? fiCategoriaId, int fiUsuarioId, string? rol, CancellationToken ct = default,
        int? fiCategoriaContableId = null, bool cambiarCategoriaContable = false)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!acciones.PuedeCambiarPrioridad) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para clasificar el ticket", FbSucces = false };
        var t = det.Ticket;
        fiPrioridadId = fiPrioridadId is > 0 ? fiPrioridadId : null;
        fiCategoriaId = fiCategoriaId is > 0 ? fiCategoriaId : null;
        if (fiPrioridadId == null && !t.FiPrioridadId.HasValue)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Seleccione la prioridad", FbSucces = false };

        var mensajes = new List<string>();
        RespuestaSp? ultima = null;
        if (fiPrioridadId.HasValue && fiPrioridadId != t.FiPrioridadId)
        {
            ultima = await _tickets.CambiarPrioridadAsync(fiTicketId, fiPrioridadId.Value, fiUsuarioId, ct);
            if (!ultima.FbSucces) return ultima;
            mensajes.Add(ultima.FcMensaje);
        }
        if (fiCategoriaId != t.FiCategoriaId)
        {
            var rc = await _tickets.CambiarCategoriaAsync(fiTicketId, fiCategoriaId, fiUsuarioId, ct);
            if (!rc.FbSucces)
            {
                if (ultima == null) return rc;
                await NotificarAsync(ultima, fiTicketId);
                rc.FcMensaje = $"{ultima.FcMensaje}, pero no se pudo guardar la categoría: {rc.FcMensaje}";
                return rc;
            }
            ultima = rc;
            mensajes.Add(rc.FcMensaje);
        }
        // Mig 133: categoría contable (OPEX / CAPEX), opcional y corregible.
        fiCategoriaContableId = fiCategoriaContableId is > 0 ? fiCategoriaContableId : null;
        if (cambiarCategoriaContable && fiCategoriaContableId != t.FiCategoriaContableId)
        {
            var rcc = await _tickets.CambiarCategoriaContableAsync(fiTicketId, fiCategoriaContableId, fiUsuarioId, ct);
            if (!rcc.FbSucces)
            {
                if (ultima == null) return rcc;
                await NotificarAsync(ultima, fiTicketId);
                rcc.FcMensaje = $"{string.Join(". ", mensajes)}, pero no se pudo guardar la categoría contable: {rcc.FcMensaje}";
                return rcc;
            }
            ultima = rcc;
            mensajes.Add(rcc.FcMensaje);
        }
        if (ultima == null) return new RespuestaSp { FiCodigo = 200, FcMensaje = "No hubo cambios", FbSucces = true };
        ultima.FcMensaje = string.Join(". ", mensajes);
        return await NotificarAsync(ultima, fiTicketId);
    }

    public async Task<RespuestaSp> GuardarEjecucionAsync(
        int fiTicketId, DateTime? inicio, DateTime? fin, decimal? horas, decimal? manoObra, decimal? proveedor,
        string? diagnostico, string? causa, string? trabajo, string? preventivas, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces) return det.Cabecera;
        if (!acciones.PuedeEjecucion) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para editar el trabajo realizado", FbSucces = false };
        var resp = await _tickets.GuardarEjecucionAsync(fiTicketId, inicio, fin, horas, manoObra, proveedor, diagnostico, causa, trabajo, preventivas, fiUsuarioId, ct);
        if (resp.FbSucces)
            await _correos.EncolarEjecucionAsync(fiTicketId, string.IsNullOrWhiteSpace(trabajo) ? diagnostico : trabajo, fiUsuarioId);
        return await NotificarAsync(resp, fiTicketId);
    }

    public async Task<RespuestaSp> GuardarMaterialAsync(int? fiId, int fiTicketId, string desc, decimal cant, string? unidad, decimal costo, string? codigoSap, string? bodega, int fiUsuarioId, string? rol, IReadOnlyCollection<string> permisos, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct, permisos);
        if (!det.Cabecera.FbSucces) return det.Cabecera;
        if (!acciones.PuedeMateriales) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para materiales", FbSucces = false };
        // Bodega la elige Compras después; Mantenimiento no la envía.
        return await NotificarAsync(await _tickets.GuardarMaterialAsync(fiId, fiTicketId, desc, cant, unidad, costo, codigoSap, null, fiUsuarioId, ct), fiTicketId);
    }

    /// <summary>Guarda varias filas de material de una vez (grilla del modal). Bodega queda NULL.</summary>
    public async Task<RespuestaSp> GuardarMaterialesLoteAsync(int fiTicketId, string fjMateriales, int fiUsuarioId, string? rol, IReadOnlyCollection<string> permisos, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct, permisos);
        if (!det.Cabecera.FbSucces) return det.Cabecera;
        if (!acciones.PuedeMateriales) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para materiales", FbSucces = false };
        if (string.IsNullOrWhiteSpace(fjMateriales))
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Agregue al menos un material", FbSucces = false };
        return await NotificarAsync(await _tickets.GuardarMaterialesLoteAsync(fiTicketId, fjMateriales, fiUsuarioId, ct), fiTicketId);
    }

    public async Task<RespuestaSp> EliminarMaterialAsync(int fiId, int fiTicketId, int fiUsuarioId, string? rol, IReadOnlyCollection<string> permisos, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct, permisos);
        if (!det.Cabecera.FbSucces) return det.Cabecera;
        if (!acciones.PuedeMateriales) return new RespuestaSp { FiCodigo = 403, FcMensaje = "No tiene permiso para materiales", FbSucces = false };
        return await NotificarAsync(await _tickets.EliminarMaterialAsync(fiId, fiUsuarioId, ct), fiTicketId);
    }

    /// <summary>
    /// Presupuesto del proveedor externo: sube la cotización (adjunto etapa COTIZACION) y registra el presupuesto.
    /// Si el SP lo rechaza, se borra el adjunto para no dejar archivos sueltos. Avisa por correo a quien aprueba
    /// el primer nivel configurado (mig 118).
    /// </summary>
    public async Task<RespuestaSp> GuardarPresupuestoAsync(int fiTicketId, decimal monto, string? descripcion, IFormFile? cotizacion,
        int fiUsuarioId, string? rol, IReadOnlyCollection<string> permisos, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct, permisos);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!acciones.PuedePresupuesto) return Prohibido("No puede registrar un presupuesto en este ticket");
        if (monto <= 0) return new RespuestaSp { FiCodigo = 400, FcMensaje = "Escriba el monto del presupuesto", FbSucces = false };
        if (cotizacion == null || cotizacion.Length == 0)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Adjunte la cotización del proveedor", FbSucces = false };

        var adj = await _adjuntos.GuardarAsync(AdjuntoServicio.EntidadTicket, fiTicketId, AdjuntoServicio.EtapaCotizacion, cotizacion, fiUsuarioId, ct);
        if (!adj.FbSucces) return adj;
        var adjuntoId = IdDe(adj.FjData, "adjunto") ?? 0;

        var resp = await _tickets.PresupuestoGuardarAsync(fiTicketId, monto, descripcion, adjuntoId, fiUsuarioId, ct);
        if (!resp.FbSucces)
        {
            if (adjuntoId > 0) await _adjuntos.EliminarAsync(adjuntoId, fiUsuarioId, CancellationToken.None);
            return resp;
        }
        await AvisarAprobadoresPresupuestoAsync(fiTicketId, IdDe(resp.FjData, "nivel"),
            $"L {monto:N2}" + (string.IsNullOrWhiteSpace(descripcion) ? "" : $" · {descripcion.Trim()}"),
            fiUsuarioId, IdDe(resp.FjData, "presupuesto") ?? IdDe(resp.FjData, "ticketpresupuesto"));
        return await NotificarAsync(resp, fiTicketId);
    }

    /// <summary>
    /// Aprobación escalonada (mig 118): el aprobador del nivel actual aprueba (solo dentro de su límite), rechaza o escala
    /// al siguiente nivel. Rechazar y escalar exigen comentario. Al escalar avisa al siguiente aprobador; al aprobar o
    /// rechazar avisa a mantenimiento.
    /// </summary>
    public async Task<RespuestaSp> DecidirPresupuestoAsync(int fiTicketId, int fiPresupuestoId, string? accion, string? comentario,
        int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        accion = (accion ?? "").Trim().ToUpperInvariant();
        if (accion is not (AccionesPresupuesto.Aprobar or AccionesPresupuesto.Rechazar or AccionesPresupuesto.Escalar))
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "La acción debe ser aprobar, rechazar o escalar", FbSucces = false };
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!acciones.PuedeDecidirPresupuesto || acciones.PresupuestoPendienteId != fiPresupuestoId)
            return Prohibido("No le corresponde revisar este presupuesto en su nivel actual");
        if (accion == AccionesPresupuesto.Aprobar && !acciones.PuedeAprobarPresupuesto)
            return new RespuestaSp { FiCodigo = 409, FcMensaje = $"El monto excede su límite de aprobación (L {acciones.PresupuestoLimiteNivel:N2}). Escálelo al siguiente nivel.", FbSucces = false };
        if (accion == AccionesPresupuesto.Escalar && !acciones.PuedeEscalarPresupuesto)
            return new RespuestaSp { FiCodigo = 409, FcMensaje = "Este es el último nivel de aprobación; apruebe o rechace el presupuesto", FbSucces = false };
        if (accion != AccionesPresupuesto.Aprobar && string.IsNullOrWhiteSpace(comentario))
            return new RespuestaSp { FiCodigo = 400, FcMensaje = accion == AccionesPresupuesto.Rechazar ? "Escriba el motivo del rechazo" : "Escriba el motivo para escalar", FbSucces = false };

        var resp = await _tickets.PresupuestoDecidirAsync(fiPresupuestoId, fiTicketId, accion, comentario, fiUsuarioId, ct);
        if (resp.FbSucces)
        {
            await _tickets.PresupuestoTokenInvalidarAsync(fiPresupuestoId, fiUsuarioId, CancellationToken.None);
            var p = det.Presupuestos.FirstOrDefault(x => x.FiId == fiPresupuestoId);
            var extra = $"L {p?.FnMonto:N2}" + (string.IsNullOrWhiteSpace(comentario) ? "" : $" · {comentario.Trim()}");
            if (accion == AccionesPresupuesto.Escalar)
                await AvisarAprobadoresPresupuestoAsync(fiTicketId, IdDe(resp.FjData, "nivel"),
                    $"{extra} (escalado por {acciones.PresupuestoNivelActualNombre?.ToLowerInvariant() ?? "el nivel anterior"})",
                    fiUsuarioId, fiPresupuestoId);
            else
                await _correos.EncolarPresupuestoAsync(fiTicketId,
                    accion == AccionesPresupuesto.Aprobar ? EventosCorreo.PresupuestoAprobado : EventosCorreo.PresupuestoRechazado, extra, fiUsuarioId);
        }
        return await NotificarAsync(resp, fiTicketId);
    }

    /// <summary>
    /// Confirma decisión desde enlace del correo (mig 140): valida token, llama DecidirPresupuesto y consume el token.
    /// Callers: TicketsController.ConfirmarPresupuesto POST. User: "no aprueba con un GET" / "misma lógica de DecidirPresupuesto".
    /// </summary>
    public async Task<(RespuestaSp Resp, PresupuestoTokenModelo? Token)> ObtenerTokenPresupuestoAsync(string? token, int fiUsuarioId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(token))
            return (new RespuestaSp { FiCodigo = 400, FcMensaje = "El enlace no es válido", FbSucces = false }, null);
        var r = await _tickets.PresupuestoTokenObtenerAsync(token.Trim(), ct);
        if (!r.FbSucces) return (r, null);
        var t = r.Datos.FirstOrDefault();
        if (t == null)
            return (new RespuestaSp { FiCodigo = 404, FcMensaje = "El enlace no existe o ya no es válido", FbSucces = false }, null);
        if (t.FiUsuarioId != fiUsuarioId)
            return (new RespuestaSp { FiCodigo = 403, FcMensaje = "Este enlace es para otro aprobador. Inicie sesión con la cuenta que recibió el correo.", FbSucces = false }, t);
        return (r, t);
    }

    public async Task<RespuestaSp> DecidirPresupuestoPorTokenAsync(string? token, string? comentario, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (cab, tk) = await ObtenerTokenPresupuestoAsync(token, fiUsuarioId, ct);
        if (!cab.FbSucces || tk == null) return cab;

        var estado = (tk.FcEstadoToken ?? "").ToUpperInvariant();
        if (estado == "USADO")
            return new RespuestaSp { FiCodigo = 409, FcMensaje = "Este enlace ya fue utilizado", FbSucces = false };
        if (estado == "VENCIDO")
            return new RespuestaSp { FiCodigo = 409, FcMensaje = "Este enlace ya venció. Revise el presupuesto desde el sistema.", FbSucces = false };
        if (estado == "DECIDIDO")
            return new RespuestaSp { FiCodigo = 409, FcMensaje = "Este presupuesto ya fue decidido", FbSucces = false };
        if (estado == "NIVEL")
            return new RespuestaSp { FiCodigo = 409, FcMensaje = "Este presupuesto ya no está pendiente en su nivel", FbSucces = false };
        if (estado != "OK")
            return new RespuestaSp { FiCodigo = 409, FcMensaje = "Este enlace ya no es válido", FbSucces = false };

        // DecidirPresupuestoAsync ya invalida los tokens del presupuesto al tener éxito.
        return await DecidirPresupuestoAsync(tk.FiTicketId, tk.FiPresupuestoId, tk.FcAccion, comentario, fiUsuarioId, rol, ct);
    }

    /// <summary>
    /// Correo a los aprobadores del nivel con tokens Aprobar/Rechazar (mig 140).
    /// Si ninguno tiene correo, se usa el aviso general de presupuesto enviado.
    /// </summary>
    private async Task AvisarAprobadoresPresupuestoAsync(int fiTicketId, int? fiNivel, string extra, int fiUsuarioId, int? fiPresupuestoId = null)
    {
        var destinatarios = new List<FM.OrigenDatos.Modelos.Correo.CorreoDestinatarioModelo>();
        if (fiNivel is > 0)
        {
            var r = await _tickets.PresupuestoAprobadoresListarAsync(fiNivel.Value, CancellationToken.None);
            if (r.FbSucces) destinatarios = r.Datos;
        }

        Dictionary<int, (string UrlAprobar, string UrlRechazar)>? urls = null;
        if (fiPresupuestoId is > 0 && fiNivel is > 0 && destinatarios.Count > 0)
        {
            urls = new Dictionary<int, (string, string)>();
            foreach (var d in destinatarios.Where(x => x.FiUsuarioId is > 0).GroupBy(x => x.FiUsuarioId!.Value).Select(g => g.First()))
            {
                var tokA = GenerarTokenSeguro();
                var tokR = GenerarTokenSeguro();
                var crear = await _tickets.PresupuestoTokenCrearAsync(fiPresupuestoId.Value, fiTicketId, fiNivel.Value,
                    d.FiUsuarioId!.Value, tokA, tokR, fiUsuarioId, CancellationToken.None);
                if (!crear.FbSucces) continue;
                urls[d.FiUsuarioId.Value] = (
                    PlantillaCorreo.UrlConfirmarPresupuesto(_smtp.UrlBase, tokA),
                    PlantillaCorreo.UrlConfirmarPresupuesto(_smtp.UrlBase, tokR));
            }
        }

        var n = destinatarios.Count > 0
            ? await _correos.EncolarPresupuestoAprobadoresAsync(fiTicketId, destinatarios, extra, fiUsuarioId, urls)
            : 0;
        if (n <= 0) await _correos.EncolarPresupuestoAsync(fiTicketId, EventosCorreo.PresupuestoEnviado, extra, fiUsuarioId);
    }

    private static string GenerarTokenSeguro()
    {
        var bytes = RandomNumberGenerator.GetBytes(32);
        return Convert.ToHexString(bytes).ToLowerInvariant();
    }

    /// <summary>
    /// Envía Excel de materiales a Compras y registra fdEnvioCompras (mig 141).
    /// Callers: TicketsController.EnviarACompras. User: "Botón en el ticket Enviar a compras".
    /// </summary>
    public async Task<RespuestaSp> EnviarMaterialesAComprasAsync(int fiTicketId, int fiUsuarioId, string? rol, IReadOnlyCollection<string> permisos, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct, permisos);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (acciones.ComprasBloqueado)
            return new RespuestaSp { FiCodigo = 409, FcMensaje = "La lista ya se envió a Compras. Para enviarla de nuevo, un jefe debe autorizar el reenvío.", FbSucces = false };
        if (!acciones.PuedeEnviarCompras) return Prohibido("No puede enviar materiales a compras en este ticket");
        if (det.Materiales.Count == 0)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Agregue al menos un material antes de enviar a compras", FbSucces = false };

        var para = await LeerParametroAsync(ClaveCorreoCompras, ct);
        if (string.IsNullOrWhiteSpace(para))
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Configure el parámetro CORREO_COMPRAS (Catálogos → Parámetros) con el correo de Compras", FbSucces = false };

        // Primero se reserva el envío (bloquea la fila): dos clics seguidos no mandan dos correos.
        var marcar = await _tickets.ComprasMarcarEnvioAsync(fiTicketId, fiUsuarioId, ct);
        if (!marcar.FbSucces) return marcar;

        var ok = false;
        try
        {
            var excel = _exportacion.ExcelMaterialesCompras(det.Ticket.FcNumero, det.Materiales);
            ok = await _correos.EncolarMaterialesComprasAsync(fiTicketId, para.Trim(), excel, det.Materiales.Count, fiUsuarioId, CancellationToken.None);
        }
        finally
        {
            if (!ok) await _tickets.ComprasRevertirEnvioAsync(fiTicketId, !det.Ticket.FdEnvioCompras.HasValue, fiUsuarioId, CancellationToken.None);
        }
        if (!ok)
            return new RespuestaSp { FiCodigo = 500, FcMensaje = "No se pudo preparar el correo a Compras. Intente de nuevo.", FbSucces = false };

        return await NotificarAsync(new RespuestaSp
        {
            FiCodigo = 200,
            FcMensaje = $"La lista con {det.Materiales.Count} material(es) quedó en camino a Compras ({para.Trim()}). En Materiales puede ver si el correo se entregó.",
            FbSucces = true,
            FjData = marcar.FjData
        }, fiTicketId);
    }

    /// <summary>Mig 162: Jefatura, Gerencia o ADMIN autoriza un reenvío (lo valida también el SP).</summary>
    public async Task<RespuestaSp> AutorizarReenvioComprasAsync(int fiTicketId, string? motivo, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!acciones.PuedeAutorizarReenvioCompras) return Prohibido("No puede autorizar el reenvío a Compras en este ticket");
        return await NotificarAsync(await _tickets.ComprasAutorizarReenvioAsync(fiTicketId, motivo, fiUsuarioId, ct), fiTicketId);
    }

    private async Task<string?> LeerParametroAsync(string clave, CancellationToken ct)
    {
        var lista = await _catalogos.ParametroListarAsync(soloActivos: true, ct);
        if (!lista.FbSucces) return null;
        return lista.Datos.FirstOrDefault(p => string.Equals(p.FcClave, clave, StringComparison.OrdinalIgnoreCase))?.FcValor;
    }

    /// <summary>
    /// Encuesta (mig 132): conforme → VALIDADO/CERRADO; no conforme → REABRE el mismo ticket (EN_PROCESO) + correo.
    /// </summary>
    public async Task<RespuestaSp> GuardarEncuestaAsync(int fiTicketId, int calificacion, bool conforme, string? comentario, int fiUsuarioId, CancellationToken ct = default)
    {
        if (!conforme && string.IsNullOrWhiteSpace(comentario))
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Escriba qué sigue fallando para que mantenimiento lo revise", FbSucces = false };
        var resp = await _tickets.GuardarEncuestaAsync(fiTicketId, calificacion, conforme, comentario, fiUsuarioId, ct);
        if (!resp.FbSucces) return resp;
        if (conforme)
            await _correos.EncolarCambioEstadoAsync(fiTicketId, EstadosTicket.Cerrado, null, fiUsuarioId);
        else
            await _correos.EncolarNoConformeAsync(fiTicketId, comentario, fiUsuarioId);
        return await NotificarAsync(resp, fiTicketId);
    }

    public async Task<RespuestaSp> AgregarComentarioAsync(int fiTicketId, string comentario, bool interno, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!acciones.PuedeComentar) return Prohibido("No tiene permiso para comentar este ticket");
        // Solo el personal puede dejar comentarios internos.
        if (interno && !await PuedeVerTodosAsync(fiUsuarioId, ct)) interno = false;
        return await NotificarAsync(await _tickets.AgregarComentarioAsync(fiTicketId, comentario, interno, fiUsuarioId, ct), fiTicketId);
    }

    /// <summary>Mig 167: el solicitante elimina (borrado lógico) su ticket en RECIBIDO. El SP lo valida también.</summary>
    public async Task<RespuestaSp> EliminarAsync(int fiTicketId, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!acciones.PuedeEliminar) return Prohibido("Solo el solicitante puede eliminar el ticket y únicamente mientras está en Recibido");
        return await NotificarAsync(await _tickets.EliminarAsync(fiTicketId, fiUsuarioId, ct), fiTicketId);
    }

    // ===== Recordatorio diario de SLA vencido (migración 93) =====

    /// <summary>Quién puede apagar/encender el recordatorio: ADMIN, JEFATURA y MANTENIMIENTO (el SP lo valida también).</summary>
    public static bool PuedeCambiarRecordatorioSla(string? rol) => EsMant(rol) || EsJefatura(rol);

    public async Task<TicketRecordatorioSlaModelo?> ObtenerRecordatorioSlaAsync(int fiTicketId, CancellationToken ct = default)
    {
        var resp = await _tickets.RecordatorioSlaObtenerAsync(fiTicketId, ct);
        return resp.FbSucces ? resp.Datos.FirstOrDefault() : null;
    }

    public async Task<RespuestaSp> CambiarRecordatorioSlaAsync(int fiTicketId, bool sinRecordatorio, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, _) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!PuedeCambiarRecordatorioSla(rol)) return Prohibido("No tiene permiso para cambiar los recordatorios de SLA");
        return await NotificarAsync(await _tickets.RecordatorioSlaCambiarAsync(fiTicketId, sinRecordatorio, fiUsuarioId, ct), fiTicketId);
    }

    // ===== Adjuntos del ticket (con control de acceso) =====

    public int MaxAdjuntosPorSubida => _adjuntos.MaxPorSubida;
    public int MaxMbAdjunto => Math.Max(1, _optAdjuntos.TamanoMaximoMB);

    /// <summary>¿Puede cargar evidencia ANTES/DESPUES? (misma regla que SubirAdjuntoAsync).</summary>
    public static bool PuedeCargarEvidencia(string? rol) => EsMant(rol) || EsJefatura(rol);

    public async Task<RespuestaSp> SubirAdjuntoAsync(int fiTicketId, string? etapa, IFormFile archivo, int fiUsuarioId, string? rol, CancellationToken ct = default,
        IReadOnlyCollection<string>? permisos = null)
    {
        var (det, acciones) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct, permisos);
        if (!det.Cabecera.FbSucces || det.Ticket == null) return det.Cabecera;
        if (!acciones.PuedeAdjuntos && !(etapa != null && etapa.Equals(AdjuntoServicio.EtapaCompra, StringComparison.OrdinalIgnoreCase) && acciones.PuedeSubirOrdenCompra))
            return Prohibido("No tiene permiso para adjuntar archivos a este ticket");

        var et = AdjuntoServicio.NormalizarEtapa(string.IsNullOrWhiteSpace(etapa) ? "SOLICITUD" : etapa);
        if (et == null)
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "La etapa debe ser SOLICITUD, ANTES, DESPUES, COTIZACION o COMPRA", FbSucces = false };
        // Evidencia ANTES/DESPUES y cotización (Registrar trabajo, reunión 2026-12-03) solo la carga mantenimiento o jefatura.
        if ((et is "ANTES" or "DESPUES" or AdjuntoServicio.EtapaCotizacion) && !PuedeCargarEvidencia(rol))
            return Prohibido("Solo mantenimiento puede cargar evidencia o cotizaciones");
        // Orden de compra (mig 141/142).
        if (et == AdjuntoServicio.EtapaCompra)
        {
            if (!acciones.PuedeSubirOrdenCompra) return Prohibido("No puede subir la orden de compra en este ticket");
            var adj = await _adjuntos.GuardarAsync(AdjuntoServicio.EntidadTicket, fiTicketId, et, archivo, fiUsuarioId, ct);
            if (adj.FbSucces) await _tickets.ComprasMarcarOrdenAsync(fiTicketId, fiUsuarioId, CancellationToken.None);
            return await NotificarAsync(adj, fiTicketId);
        }

        return await NotificarAsync(await _adjuntos.GuardarAsync(AdjuntoServicio.EntidadTicket, fiTicketId, et, archivo, fiUsuarioId, ct), fiTicketId);
    }

    public async Task<RespuestaSp<AdjuntoModelo>> ListarAdjuntosAsync(int fiTicketId, string? etapa, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (det, _) = await ObtenerAsync(fiTicketId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null)
            return new RespuestaSp<AdjuntoModelo> { FiCodigo = det.Cabecera.FiCodigo, FcMensaje = det.Cabecera.FcMensaje, FbSucces = false };
        return await _adjuntos.ListarAsync(AdjuntoServicio.EntidadTicket, fiTicketId, etapa, ct);
    }

    /// <summary>Adjunto para descargar, solo si el usuario puede ver su ticket.</summary>
    public async Task<(RespuestaSp Cabecera, AdjuntoModelo? Adjunto, string? RutaFisica)> ObtenerAdjuntoParaDescargaAsync(
        int fiAdjuntoId, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (cab, adj) = await _adjuntos.ObtenerAsync(fiAdjuntoId, ct);
        if (!cab.FbSucces || adj == null) return (cab, null, null);
        if (!string.Equals(adj.FcEntidad, AdjuntoServicio.EntidadTicket, StringComparison.OrdinalIgnoreCase))
            return (Prohibido("No tiene permiso para ver este adjunto"), null, null);

        var (det, _) = await ObtenerAsync(adj.FiEntidadId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null)
            return (Prohibido("No tiene permiso para ver este adjunto"), null, null);

        return await _adjuntos.ObtenerParaDescargaAsync(fiAdjuntoId, ct);
    }

    /// <summary>Elimina un adjunto: requiere poder adjuntar en el ticket y ser el autor o de mantenimiento.</summary>
    public async Task<RespuestaSp> EliminarAdjuntoAsync(int fiAdjuntoId, int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var (cab, adj) = await _adjuntos.ObtenerAsync(fiAdjuntoId, ct);
        if (!cab.FbSucces || adj == null) return cab;
        if (!string.Equals(adj.FcEntidad, AdjuntoServicio.EntidadTicket, StringComparison.OrdinalIgnoreCase))
            return Prohibido("No tiene permiso para eliminar este adjunto");

        var (det, acciones) = await ObtenerAsync(adj.FiEntidadId, fiUsuarioId, rol, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null || !acciones.PuedeAdjuntos
            || (adj.FiCreadoPor != fiUsuarioId && !EsMant(rol)))
            return Prohibido("No tiene permiso para eliminar este adjunto");

        return await NotificarAsync(await _adjuntos.EliminarAsync(fiAdjuntoId, fiUsuarioId, ct), adj.FiEntidadId);
    }
}
