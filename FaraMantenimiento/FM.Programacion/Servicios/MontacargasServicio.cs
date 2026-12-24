using System.Globalization;
using System.Text;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Adjunto;
using FM.OrigenDatos.Modelos.Montacargas;
using FM.OrigenDatos.Modelos.Seguridad;
using FM.OrigenDatos.Repositorios;
using FM.Programacion.Servicios.Correo;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;

namespace FM.Programacion.Servicios;

// Callers: MontacargasController
// API: equipos (listar/obtener/guardar/activar), opciones, registros (guardar + ticket automático, listar, obtener)
// Reglas: validaciones por tipo de registro; las fotos/videos van siempre al registro (adjunto, entidad MONTACARGAS);
//         una falla crea una solicitud propia del módulo (MC-AAAA-000001, mig 155). Solo si CrearTickets = true (hoy false)
//         se crearía además un ticket de Mantenimiento (categoría MONTACARGAS).

public static class MontacargasTipos
{
    public const string Inspeccion = "INSPECCION";
    public const string Anomalia = "ANOMALIA";
    public const string Gas = "GAS";
    public const string Salida = "SALIDA";
    public const string Recepcion = "RECEPCION";

    public static readonly IReadOnlyList<(string Codigo, string Nombre)> Todos = new[]
    {
        (Inspeccion, "Inspección preoperacional / checklist"),
        (Anomalia, "Reporte de anomalía o falla operativa"),
        (Gas, "Abastecimiento de gas LPG"),
        (Salida, "Envío / salida de montacargas"),
        (Recepcion, "Recepción / llegada de montacargas")
    };

    public static readonly IReadOnlyList<(string Codigo, string Nombre)> Turnos = new[]
    {
        ("DIA", "Día"), ("NOCHE", "Noche"), ("DESCARGA", "Descarga")
    };

    public static readonly IReadOnlyList<(string Codigo, string Nombre)> Resultados = new[]
    {
        ("SIN_FALLA", "Sin falla / equipo en buenas condiciones"),
        ("CON_FALLA", "Con falla / requiere revisión"),
        ("NO_SEGURO", "No seguro / no opera, notifique al supervisor")
    };

    public static readonly IReadOnlyList<(string Codigo, string Nombre)> PuedeOperar = new[]
    {
        ("SI", "Sí, puede operar"), ("REVISION", "Requiere revisión"), ("NO", "No puede operar")
    };

    public static readonly IReadOnlyList<(string Codigo, string Nombre)> GruposChecklist = new[]
    {
        ("CHK_GENERAL", "Inspección general"),
        ("CHK_CONTROLES", "Controles y dispositivos"),
        ("CHK_HIDRAULICO", "Sistema hidráulico y elevación"),
        ("CHK_MOTOR", "Motor y funcionamiento"),
        ("CHK_SEGURIDAD", "Condición general y seguridad")
    };

    /// <summary>Montacargas es un módulo aparte: por ahora NO crea tickets en Mantenimiento
    /// (no atiende maquinaria y los rechazaría). Poner en true cuando se defina a quién van.</summary>
    public static readonly bool CrearTickets = false;

    public const string GrupoZona = "ZONA_FALLA";
    public const string GrupoMotivo = "MOTIVO_TRASLADO";
    public const string GrupoCondicion = "CONDICION";

    public static string Nombre(IReadOnlyList<(string Codigo, string Nombre)> lista, string? codigo) =>
        lista.FirstOrDefault(x => x.Codigo == codigo).Nombre ?? codigo ?? "";
}

/// <summary>Estados del flujo de una solicitud de montacargas (mig 155) y sus transiciones (las mismas que valida el SP).</summary>
public static class MontacargasSolicitudEstados
{
    public const string Pendiente = "PENDIENTE";
    public const string EnRevision = "EN_REVISION";
    public const string EnTaller = "EN_TALLER";
    public const string Resuelta = "RESUELTA";
    public const string Rechazada = "RECHAZADA";

    /// <summary>Estados a los que se puede pasar desde <paramref name="actual"/>.</summary>
    public static IReadOnlyList<string> Siguientes(string? actual) => actual switch
    {
        Pendiente => new[] { EnRevision, Rechazada },
        EnRevision => new[] { EnTaller, Resuelta, Rechazada },
        EnTaller => new[] { Resuelta },
        _ => Array.Empty<string>()
    };

    /// <summary>Resolver o rechazar exige comentario.</summary>
    public static bool RequiereComentario(string? estado) => estado is Resuelta or Rechazada;
}

/// <summary>Resultado de guardar un registro: respuesta del SP + solicitud del módulo (si hubo falla) + ticket (solo si CrearTickets).</summary>
public class MontacargasGuardarResultado
{
    public RespuestaSp Respuesta { get; set; } = new();
    public int RegistroId { get; set; }
    public int? SolicitudId { get; set; }
    public string? SolicitudNumero { get; set; }
    public int? TicketId { get; set; }
    public string? Aviso { get; set; }
}

public class MontacargasServicio
{
    private readonly MontacargasRepositorio _repo;
    private readonly TicketServicio _tickets;
    private readonly CatalogoServicio _catalogos;
    private readonly AdjuntoServicio _adjuntos;
    private readonly CorreoServicio _correos;
    private readonly CorreoPendienteServicio _correosBienvenida;
    private readonly ILogger<MontacargasServicio> _log;

    // CorreoServicio y CorreoPendienteServicio no dependen de MontacargasServicio: sin dependencia circular.
    public MontacargasServicio(MontacargasRepositorio repo, TicketServicio tickets, CatalogoServicio catalogos,
        AdjuntoServicio adjuntos, CorreoServicio correos, CorreoPendienteServicio correosBienvenida,
        ILogger<MontacargasServicio> log)
    {
        _repo = repo;
        _tickets = tickets;
        _catalogos = catalogos;
        _adjuntos = adjuntos;
        _correos = correos;
        _correosBienvenida = correosBienvenida;
        _log = log;
    }

    // ================= Alcance (mig 157) =================

    /// <summary>Alcance del usuario en sesión calculado por la BD (nivel, sucursal, permisos de revisar/gestionar/usuarios).
    /// 401/403 en la cabecera si no tiene acceso al módulo.</summary>
    public Task<RespuestaSp<MontacargasAlcanceModelo>> AlcanceAsync(int fiUsuarioId, CancellationToken ct = default) =>
        _repo.AlcanceAsync(fiUsuarioId, ct);

    // ================= Equipos =================

    public Task<RespuestaSp<MontacargasModelo>> ListarAsync(int? fiSucursalId = null, bool soloActivos = false, CancellationToken ct = default) =>
        _repo.ListarAsync(fiSucursalId, soloActivos, ct);

    public async Task<MontacargasModelo?> ObtenerAsync(int fiId, CancellationToken ct = default)
    {
        var r = await _repo.ObtenerAsync(fiId, ct);
        return r.FbSucces ? r.Datos.FirstOrDefault() : null;
    }

    public Task<RespuestaSp> GuardarAsync(int? fiId, string? fcCodigo, string? fcNombre, int fiSucursalId, int? fiUbicacionId,
        int? fiActivoId, string? fcMarca, string? fcModelo, decimal? fnHorometro, string? fcBodega, string? fcCombustible, int fiUsuarioId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(fcCodigo) || string.IsNullOrWhiteSpace(fcNombre))
            return Task.FromResult(Error(400, "El código y el nombre son obligatorios"));
        if (fiSucursalId <= 0)
            return Task.FromResult(Error(400, "La sucursal es obligatoria"));
        return _repo.GuardarAsync(fiId, fcCodigo.Trim(), fcNombre.Trim(), fiSucursalId, fiUbicacionId, fiActivoId,
            fcMarca, fcModelo, fnHorometro ?? 0, fcBodega, fcCombustible, fiUsuarioId, ct);
    }

    public Task<RespuestaSp> ActivarAsync(int fiId, bool activo, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.ActivarAsync(fiId, activo, fiUsuarioId, ct);

    /// <summary>Sucursales del módulo en su orden (mig 164). Las inactivas van al final.</summary>
    public async Task<List<MontacargasSucursalModelo>> SucursalesAsync(CancellationToken ct = default)
    {
        var r = await _repo.SucursalesAsync(ct);
        return r.FbSucces ? r.Datos : new();
    }

    public Task<MontacargasSucursalAdminResultado> SucursalesAdminAsync(CancellationToken ct = default) => _repo.SucursalesAdminAsync(ct);

    public Task<RespuestaSp> SucursalGuardarAsync(int fiSucursalId, string? fcNombre, int fiOrden, bool fbActivo, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.SucursalGuardarAsync(fiSucursalId, fcNombre, fiOrden, fbActivo, fiUsuarioId, ct);

    public async Task<List<MontacargasOpcionModelo>> OpcionesAsync(CancellationToken ct = default)
    {
        var r = await _repo.OpcionesAsync(ct);
        return r.FbSucces ? r.Datos : new();
    }

    // ================= Registros =================

    /// <summary>fiUsuarioId = usuario en sesión (siempre). El SP decide qué registros ve (todas / su sucursal / solo los suyos).</summary>
    public Task<RespuestaSp<MontacargasRegistroListaModelo>> RegistroListarAsync(DateTime? desde, DateTime? hasta, int? fiSucursalId,
        int? fiMontacargasId, string? fcTipo, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.RegistroListarAsync(desde, hasta, fiSucursalId, fiMontacargasId, fcTipo, fiUsuarioId, ct);

    /// <summary>Fuera de alcance: cabecera 404 (el SP no revela si existe).</summary>
    public Task<MontacargasRegistroObtenerResultado> RegistroObtenerAsync(int fiId, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.RegistroObtenerAsync(fiId, fiUsuarioId, ct);

    public async Task<MontacargasGuardarResultado> RegistroGuardarAsync(MontacargasRegistroEntrada e, IList<IFormFile>? fotos,
        int fiUsuarioId, string? rol, CancellationToken ct = default)
    {
        var res = new MontacargasGuardarResultado();
        var opciones = await OpcionesAsync(ct);
        var error = Validar(e, opciones);
        if (error != null)
        {
            res.Respuesta = Error(400, error);
            return res;
        }

        // Solo se guardan las respuestas que aplican al tipo de registro.
        var gruposValidos = e.FcTipo switch
        {
            MontacargasTipos.Inspeccion => MontacargasTipos.GruposChecklist.Select(g => g.Codigo).ToHashSet(),
            MontacargasTipos.Anomalia => new HashSet<string> { MontacargasTipos.GrupoZona },
            _ => new HashSet<string>()
        };
        var grupoDe = opciones.ToDictionary(o => o.FiId, o => o.FcGrupo);
        e.Respuestas = e.Respuestas
            .Where(kv => grupoDe.TryGetValue(kv.Key, out var g) && gruposValidos.Contains(g))
            .ToDictionary(kv => kv.Key, kv => kv.Value);

        res.Respuesta = await _repo.RegistroGuardarAsync(e, fiUsuarioId, ct);
        if (!res.Respuesta.FbSucces) return res;
        res.RegistroId = IdDe(res.Respuesta.FjData, "montacargasregistro") ?? 0;

        if (res.RegistroId > 0)
        {
            // Fotos/videos: se guardan siempre en el registro (haya falla o no). Una rechazada no deshace el registro.
            res.Aviso = await GuardarFotosAsync(res.RegistroId, fotos, fiUsuarioId, ct);

            // Falla = mismas reglas que DecidirTicket (independiente de CrearTickets): crea la solicitud del módulo.
            var falla = DecidirTicket(e, opciones);
            if (falla != null)
            {
                try
                {
                    var motivo = falla.Value.Motivo.Length > 300 ? falla.Value.Motivo[..300] : falla.Value.Motivo;
                    var s = await _repo.SolicitudCrearAsync(res.RegistroId, falla.Value.Prioridad, motivo, fiUsuarioId, ct);
                    if (s.FbSucces)
                    {
                        res.SolicitudId = IdDe(s.FjData, "solicitud");
                        res.SolicitudNumero = TextoDe(s.FjData, "numero");
                        // Correo a encargados y gerente: solo si la solicitud se creó ahora (creada = 1) y ya están las fotos.
                        // CancellationToken.None: no se pierde el aviso si el usuario cierra la página. Nunca lanza excepción.
                        if (res.SolicitudId is > 0 && IdDe(s.FjData, "creada") == 1)
                            await _correos.EncolarMontacargasSolicitudAsync(res.SolicitudId.Value, fiUsuarioId, CancellationToken.None);
                    }
                    else
                        res.Aviso = Unir(res.Aviso, $"El registro se guardó, pero no se pudo crear la solicitud: {s.FcMensaje}");
                }
                catch (Exception ex) when (ex is not OperationCanceledException)
                {
                    _log.LogError(ex, "No se pudo crear la solicitud del registro de montacargas {RegistroId}", res.RegistroId);
                    res.Aviso = Unir(res.Aviso, "El registro se guardó, pero no se pudo crear la solicitud. Avise al administrador.");
                }
            }
        }

        var decision = MontacargasTipos.CrearTickets ? DecidirTicket(e, opciones) : null;
        if (decision == null || res.RegistroId <= 0) return res;

        var equipo = await ObtenerAsync(e.FiMontacargasId, ct);
        var (_, combos) = await _catalogos.ObtenerCombosAsync(ct);
        int? Id(IEnumerable<FM.OrigenDatos.Modelos.Catalogos.CatalogoItemModelo> l, string c) =>
            l.FirstOrDefault(x => string.Equals(x.FcCodigo, c, StringComparison.OrdinalIgnoreCase))?.FiId;

        var tipoId = Id(combos.Tipos, decision.Value.Tipo);
        var prioridadId = Id(combos.Prioridades, decision.Value.Prioridad);
        var categoriaId = Id(combos.Categorias, "MONTACARGAS") ?? Id(combos.Categorias, "OTROS");
        if (equipo == null || tipoId == null || prioridadId == null || categoriaId == null)
        {
            res.Aviso = "El registro se guardó, pero no se pudo crear el ticket (revise tipos, prioridades y la categoría MONTACARGAS).";
            return res;
        }

        var descripcion = Descripcion(e, equipo, opciones, decision.Value.Motivo, res.RegistroId);
        var t = await _tickets.CrearAsync(fiUsuarioId, equipo.FiSucursalId, equipo.FiUbicacionId, null, equipo.FiActivoId,
            tipoId.Value, categoriaId.Value, prioridadId.Value, descripcion, null, ct);
        var ticketId = t.FbSucces ? IdDe(t.FjData, "ticket") : null;
        if (ticketId is not > 0)
        {
            res.Aviso = $"El registro se guardó, pero no se pudo crear el ticket: {t.FcMensaje}";
            return res;
        }

        res.TicketId = ticketId;
        await _repo.RegistroTicketAsync(res.RegistroId, ticketId.Value, ct);

        if (fotos != null)
        {
            var rechazos = new List<string>();
            foreach (var f in fotos.Where(f => f != null && f.Length > 0).Take(_tickets.MaxAdjuntosPorSubida))
            {
                var r = await _tickets.SubirAdjuntoAsync(ticketId.Value, "SOLICITUD", f, fiUsuarioId, rol, ct);
                if (!r.FbSucces) rechazos.Add($"{Path.GetFileName(f.FileName)}: {r.FcMensaje}");
            }
            if (rechazos.Count > 0) res.Aviso = "Algunas fotos no se adjuntaron: " + string.Join("; ", rechazos);
        }
        return res;
    }

    /// <summary>Validaciones por tipo (las mismas preguntas obligatorias del Forms).</summary>
    private static string? Validar(MontacargasRegistroEntrada e, List<MontacargasOpcionModelo> opciones)
    {
        if (e.FiMontacargasId <= 0) return "Seleccione el montacargas";
        if (MontacargasTipos.Todos.All(t => t.Codigo != e.FcTipo)) return "Seleccione el tipo de registro";
        if (MontacargasTipos.Turnos.All(t => t.Codigo != e.FcTurno)) return "Seleccione el turno";
        if (e.FnHorometro is null or < 0) return "El horómetro es obligatorio";

        bool En(string grupo, int? id) => id is > 0 && opciones.Any(o => o.FiId == id && o.FcGrupo == grupo);

        switch (e.FcTipo)
        {
            case MontacargasTipos.Inspeccion:
                var grupos = MontacargasTipos.GruposChecklist.Select(g => g.Codigo).ToHashSet();
                var faltan = opciones.Where(o => grupos.Contains(o.FcGrupo) && o.FbObligatorio && !e.Respuestas.ContainsKey(o.FiId))
                                     .Select(o => o.FcNombre).ToList();
                if (faltan.Count > 0)
                    return "Faltan puntos del checklist por marcar: " + string.Join(", ", faltan.Take(5)) + (faltan.Count > 5 ? "…" : "");
                if (e.Respuestas.Values.Any(v => v is not ("BUENO" or "MALO" or "NA")))
                    return "Una respuesta del checklist no es válida";
                if (e.FbAnomalia is null) return "Indique si encontró algún problema o anomalía";
                if (e.FbAnomalia == true && string.IsNullOrWhiteSpace(e.FcDescripcionFalla))
                    return "Describa la falla o anomalía encontrada";
                if (MontacargasTipos.Resultados.All(r => r.Codigo != e.FcResultado)) return "Seleccione el resultado de la inspección";
                break;

            case MontacargasTipos.Anomalia:
                if (!e.Respuestas.Any(kv => kv.Value == "SI" && opciones.Any(o => o.FiId == kv.Key && o.FcGrupo == MontacargasTipos.GrupoZona)))
                    return "Indique dónde se presenta la anomalía o falla";
                if (string.IsNullOrWhiteSpace(e.FcDescripcionFalla)) return "Describa brevemente la falla detectada";
                if (MontacargasTipos.PuedeOperar.All(p => p.Codigo != e.FcPuedeOperar)) return "Indique si el montacargas puede seguir operando";
                break;

            case MontacargasTipos.Gas:
                if (e.FnLibrasGas is null or <= 0) return "La cantidad de gas LPG suministrada (lbs) es obligatoria";
                if (e.FbCondicionInsegura is null) return "Indique si detectó fuga, olor a gas o daño";
                break;

            case MontacargasTipos.Salida:
            case MontacargasTipos.Recepcion:
                if (!En(MontacargasTipos.GrupoMotivo, e.FiMotivoTrasladoId)) return "Seleccione el motivo del traslado";
                if (e.FiSucursalOrigenId is not > 0) return "Seleccione la sucursal de origen";
                if (string.IsNullOrWhiteSpace(e.FcAreaOrigen)) return "Indique la bodega / área de origen";
                if (e.FiSucursalDestinoId is not > 0) return "Seleccione la sucursal de destino";
                if (string.IsNullOrWhiteSpace(e.FcAreaDestino)) return "Indique la bodega / área de destino";
                if (e.FiSucursalOrigenId == e.FiSucursalDestinoId && string.Equals(e.FcAreaOrigen?.Trim(), e.FcAreaDestino?.Trim(), StringComparison.OrdinalIgnoreCase))
                    return "El origen y el destino no pueden ser iguales";
                if (string.IsNullOrWhiteSpace(e.FcResponsable))
                    return e.FcTipo == MontacargasTipos.Salida ? "Indique quién entrega el montacargas" : "Indique quién le entregó el montacargas";
                if (!En(MontacargasTipos.GrupoCondicion, e.FiCondicionId)) return "Seleccione la condición del montacargas";
                if (e.FcTipo == MontacargasTipos.Salida && string.IsNullOrWhiteSpace(e.FcAutoriza)) return "Indique quién autoriza el traslado";
                break;
        }
        return null;
    }

    /// <summary>¿Genera ticket? Devuelve tipo y prioridad por código, o null si no aplica.</summary>
    private static (string Tipo, string Prioridad, string Motivo)? DecidirTicket(MontacargasRegistroEntrada e, List<MontacargasOpcionModelo> opciones)
    {
        switch (e.FcTipo)
        {
            case MontacargasTipos.Inspeccion:
                if (e.FcResultado == "NO_SEGURO") return ("EMERGENCIA", "CRITICA", "Inspección: equipo NO SEGURO, no opera");
                if (e.FcResultado == "CON_FALLA") return ("CORRECTIVO", "ALTA", "Inspección con falla, requiere revisión");
                if (e.FbAnomalia == true || e.Respuestas.Values.Any(v => v == "MALO"))
                    return ("CORRECTIVO", "MEDIA", "Inspección con puntos en mal estado");
                return null;
            case MontacargasTipos.Anomalia:
                return e.FcPuedeOperar switch
                {
                    "NO" => ("EMERGENCIA", "CRITICA", "Anomalía: el montacargas NO puede operar"),
                    "REVISION" => ("CORRECTIVO", "ALTA", "Anomalía: requiere revisión"),
                    _ => ("CORRECTIVO", "MEDIA", "Anomalía reportada (puede operar)")
                };
            case MontacargasTipos.Gas:
                return e.FbCondicionInsegura == true ? ("EMERGENCIA", "CRITICA", "Abastecimiento de gas: fuga, olor o daño detectado") : null;
            case MontacargasTipos.Salida:
            case MontacargasTipos.Recepcion:
                var cond = opciones.FirstOrDefault(o => o.FiId == e.FiCondicionId)?.FcCodigo;
                return cond is "FUERA_SERVICIO" or "PENDIENTE_TALLER"
                    ? ("CORRECTIVO", "ALTA", $"Traslado: equipo {opciones.First(o => o.FiId == e.FiCondicionId).FcNombre.ToLowerInvariant()}")
                    : null;
        }
        return null;
    }

    private static string Descripcion(MontacargasRegistroEntrada e, MontacargasModelo m, List<MontacargasOpcionModelo> opciones, string motivo, int registroId)
    {
        var inv = CultureInfo.InvariantCulture;
        var sb = new StringBuilder();
        sb.AppendLine($"[Montacargas] {motivo}.");
        sb.AppendLine($"Equipo: {m.FcNombre} ({m.FcCodigo}) · Turno: {MontacargasTipos.Nombre(MontacargasTipos.Turnos, e.FcTurno)} · Horómetro: {e.FnHorometro?.ToString("0.0", inv)}");
        var malos = opciones.Where(o => e.Respuestas.TryGetValue(o.FiId, out var v) && v == "MALO").Select(o => o.FcNombre).ToList();
        if (malos.Count > 0) sb.AppendLine("Puntos en mal estado: " + string.Join(", ", malos) + ".");
        var zonas = opciones.Where(o => o.FcGrupo == MontacargasTipos.GrupoZona && e.Respuestas.TryGetValue(o.FiId, out var v) && v == "SI")
                            .Select(o => o.FcNombre).ToList();
        if (zonas.Count > 0) sb.AppendLine("Zona de la falla: " + string.Join(", ", zonas) + ".");
        if (!string.IsNullOrWhiteSpace(e.FcDescripcionFalla)) sb.AppendLine("Falla: " + e.FcDescripcionFalla.Trim());
        if (!string.IsNullOrWhiteSpace(e.FcDetalleRuido)) sb.AppendLine("Ruidos / vibraciones: " + e.FcDetalleRuido.Trim());
        if (e.FnLibrasGas is > 0) sb.AppendLine($"Gas suministrado: {e.FnLibrasGas.Value.ToString("0.##", inv)} lbs.");
        if (!string.IsNullOrWhiteSpace(e.FcObservaciones)) sb.AppendLine("Observaciones: " + e.FcObservaciones.Trim());
        sb.Append($"Registro de montacargas #{registroId}.");
        return sb.ToString();
    }

    // ================= Fotos y videos del registro (entidad MONTACARGAS) =================

    /// <summary>Guarda las fotos/videos del registro con las validaciones de AdjuntoServicio (tipo, tamaño, firma).
    /// Devuelve null si todo se guardó, o un aviso indicando cuáles no se adjuntaron.</summary>
    private async Task<string?> GuardarFotosAsync(int registroId, IList<IFormFile>? fotos, int fiUsuarioId, CancellationToken ct)
    {
        var validas = fotos?.Where(f => f != null && f.Length > 0).ToList();
        if (validas == null || validas.Count == 0) return null;

        var max = _adjuntos.MaxPorSubida;
        var rechazos = new List<string>();
        foreach (var f in validas.Take(max))
        {
            var nombre = Path.GetFileName(f.FileName ?? "") ;
            try
            {
                var r = await _adjuntos.GuardarAsync(AdjuntoServicio.EntidadMontacargas, registroId, "SOLICITUD", f, fiUsuarioId, ct);
                if (!r.FbSucces) rechazos.Add($"{nombre}: {r.FcMensaje}");
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                _log.LogError(ex, "No se pudo guardar la foto {Nombre} del registro de montacargas {RegistroId}", nombre, registroId);
                rechazos.Add($"{nombre}: no se pudo guardar");
            }
        }
        if (validas.Count > max) rechazos.Add($"solo se admiten {max} archivos por registro (se omitieron {validas.Count - max})");

        return rechazos.Count == 0
            ? null
            : "El registro se guardó, pero algunos archivos no se adjuntaron: " + string.Join("; ", rechazos) + ".";
    }

    public async Task<List<AdjuntoModelo>> FotosAsync(int registroId, CancellationToken ct = default)
    {
        var r = await _adjuntos.ListarAsync(AdjuntoServicio.EntidadMontacargas, registroId, null, ct);
        return r.FbSucces ? r.Datos : new();
    }

    /// <summary>Adjunto para descargar: solo de la entidad MONTACARGAS y solo si el SP confirma (sp_montacargas_registro_acceso)
    /// que el usuario en sesión puede ver ESE registro. 403 = adjunto de otra entidad; 404 = no existe o fuera de alcance.</summary>
    public async Task<(RespuestaSp Cabecera, AdjuntoModelo? Adjunto, string? RutaFisica)> FotoParaDescargaAsync(
        int fiAdjuntoId, int fiUsuarioId, CancellationToken ct = default)
    {
        var (cab, adj) = await _adjuntos.ObtenerAsync(fiAdjuntoId, ct);
        if (!cab.FbSucces || adj == null) return (cab, null, null);

        if (!string.Equals(adj.FcEntidad, AdjuntoServicio.EntidadMontacargas, StringComparison.OrdinalIgnoreCase))
            return (Error(403, "No tiene permiso para ver este archivo"), null, null);

        var acceso = await _repo.RegistroAccesoAsync(adj.FiEntidadId, fiUsuarioId, ct);
        if (!acceso.FbSucces) return (acceso, null, null);

        return await _adjuntos.ObtenerParaDescargaAsync(fiAdjuntoId, ct);
    }

    // ================= Solicitudes (mig 155) =================

    public async Task<List<MontacargasEstadoModelo>> EstadosAsync(CancellationToken ct = default)
    {
        var r = await _repo.EstadoListarAsync(ct);
        return r.FbSucces ? r.Datos : new();
    }

    /// <summary>fiUsuarioId = usuario en sesión (siempre): el SP decide qué solicitudes ve (todas / su sucursal / las suyas).</summary>
    public Task<RespuestaSp<MontacargasSolicitudModelo>> SolicitudListarAsync(int? fiEstadoId, int? fiSucursalId, int? fiMontacargasId,
        DateTime? desde, DateTime? hasta, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.SolicitudListarAsync(fiEstadoId, fiSucursalId, fiMontacargasId, desde, hasta, fiUsuarioId, ct);

    /// <summary>Fuera de alcance: cabecera 404.</summary>
    public Task<MontacargasSolicitudObtenerResultado> SolicitudObtenerAsync(int fiId, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.SolicitudObtenerAsync(fiId, fiUsuarioId, ct);

    public async Task<MontacargasSolicitudModelo?> SolicitudPorRegistroAsync(int fiRegistroId, int fiUsuarioId, CancellationToken ct = default)
    {
        var r = await _repo.SolicitudPorRegistroAsync(fiRegistroId, fiUsuarioId, ct);
        return r.FbSucces ? r.Datos.FirstOrDefault() : null;
    }

    /// <summary>Cambia el estado. El SP valida permiso (MONTACARGAS_REVISION), alcance por sucursal, transición, comentario
    /// y que nadie apruebe su propia solicitud (salvo ADMIN / MONTACARGAS_ADMIN). Si salió bien, avisa por correo al operador.</summary>
    public async Task<RespuestaSp> SolicitudEstadoAsync(int fiId, string? estado, string? comentario, int fiUsuarioId,
        CancellationToken ct = default)
    {
        var cod = (estado ?? "").Trim().ToUpperInvariant();
        if (cod.Length == 0) return Error(400, "Seleccione el nuevo estado");
        var com = string.IsNullOrWhiteSpace(comentario) ? null : comentario.Trim();
        if (com is { Length: > 500 }) return Error(400, "El comentario no puede superar 500 caracteres");
        if (MontacargasSolicitudEstados.RequiereComentario(cod) && com == null)
            return Error(400, "El comentario es obligatorio al resolver o rechazar la solicitud");

        var resp = await _repo.SolicitudEstadoAsync(fiId, cod, com, fiUsuarioId, ct);
        // CancellationToken.None: no se pierde el aviso si el usuario cierra la página. Nunca lanza excepción.
        if (resp.FbSucces) await _correos.EncolarMontacargasEstadoAsync(fiId, fiUsuarioId, CancellationToken.None);
        return resp;
    }

    // ================= Usuarios del módulo (mig 157; pantalla MONTACARGAS_USUARIOS) =================
    // Los SP validan en la BD que el actor tenga el permiso, que el rol actual del usuario sea MONTACARGAS o
    // MONTACARGAS_REVISOR y que solo se asignen esos dos roles. Aquí solo se arma la clave y el correo de bienvenida.
    // La clave NUNCA se devuelve, se muestra ni se registra en el log.

    public Task<RespuestaSp<RolModelo>> UsuarioRolesAsync(int fiActorId, CancellationToken ct = default) =>
        _repo.UsuarioRolesAsync(fiActorId, ct);

    public Task<RespuestaSp<UsuarioModelo>> UsuariosListarAsync(int fiActorId, CancellationToken ct = default) =>
        _repo.UsuarioListarAsync(fiActorId, ct);

    /// <summary>404 si el rol actual del usuario no es del módulo.</summary>
    public Task<RespuestaSp<UsuarioModelo>> UsuarioObtenerAsync(int fiId, int fiActorId, CancellationToken ct = default) =>
        _repo.UsuarioObtenerAsync(fiId, fiActorId, ct);

    /// <summary>Crea o edita. Crear: con contraseña (mínimo 8) o, si no, correo obligatorio para enviar una generada.
    /// Mismo comportamiento y mensajes que SeguridadServicio.GuardarUsuarioAsync. Editar: la clave solo cambia si se escribe
    /// (mínimo 8) y queda con fbDebeCambiarClave = 1 (sp_montacargas_usuario_clave).</summary>
    public async Task<RespuestaSp> UsuarioGuardarAsync(int? fiId, string? fcUsuario, string? fcActiveDirectory, string? fcNombre,
        string? fcCorreo, string? fcTelefono, int fiRolId, int? fiSucursalId, string? contrasenaNueva, string? ip, int fiActorId,
        CancellationToken ct = default)
    {
        if (fiRolId <= 0) return Error(400, "Seleccione un rol.");
        if (fiSucursalId is null or < 0) return Error(400, "La sucursal es obligatoria");
        // 0 = "Todas las sucursales": va como NULL y el SP solo lo acepta para el encargado (mig 163).
        if (fiSucursalId == Constantes.Roles.TodasLasSucursales) fiSucursalId = null;

        var esNuevo = fiId is null or <= 0;
        var userName = SeguridadServicio.NormalizarUsuario(fcUsuario);
        var adName = string.IsNullOrWhiteSpace(fcActiveDirectory) ? null : SeguridadServicio.NormalizarUsuario(fcActiveDirectory);
        if (userName.Length == 0) return Error(400, "El usuario es obligatorio");
        if (string.IsNullOrWhiteSpace(fcNombre)) return Error(400, "El nombre es obligatorio");

        string? hash = null;
        string? claveGenerada = null;
        var cambiaClave = !esNuevo && !string.IsNullOrWhiteSpace(contrasenaNueva);
        if (cambiaClave && contrasenaNueva!.Length < 8) return Error(400, "La contraseña debe tener al menos 8 caracteres");
        if (esNuevo)
        {
            if (!string.IsNullOrWhiteSpace(contrasenaNueva))
            {
                if (contrasenaNueva.Length < 8) return Error(400, "La contraseña debe tener al menos 8 caracteres");
                hash = SeguridadServicio.HashClave(contrasenaNueva);
            }
            else
            {
                if (string.IsNullOrWhiteSpace(fcCorreo))
                    return Error(400, "Ingrese el correo para enviar la contraseña generada");
                claveGenerada = SeguridadServicio.GenerarClaveAleatoria();
                hash = SeguridadServicio.HashClave(claveGenerada);
            }
        }

        var correo = string.IsNullOrWhiteSpace(fcCorreo) ? null : fcCorreo.Trim();
        var resp = await _repo.UsuarioGuardarAsync(fiId, userName, adName, fcNombre.Trim(), correo, fcTelefono, fiRolId, fiSucursalId,
            hash, ip, fiActorId, ct);
        if (!resp.FbSucces) return resp;

        if (cambiaClave)
        {
            var clave = await _repo.UsuarioClaveAsync(fiId!.Value, SeguridadServicio.HashClave(contrasenaNueva!), ip, fiActorId, ct);
            if (!clave.FbSucces)
                return Error(clave.FiCodigo is >= 400 ? clave.FiCodigo : 500, "Los datos se guardaron, pero la contraseña no se cambió: " + clave.FcMensaje);
            return new RespuestaSp
            {
                FiCodigo = 200,
                FcMensaje = "Usuario actualizado y contraseña cambiada. Deberá cambiarla al entrar.",
                FbSucces = true,
                FjData = resp.FjData
            };
        }

        if (esNuevo && claveGenerada != null)
        {
            var enviado = await _correosBienvenida.EncolarBienvenidaAsync(correo!, userName, fcNombre.Trim(), claveGenerada, fiActorId, ct, adName);
            if (!enviado.FbSucces)
                return new RespuestaSp { FiCodigo = enviado.FiCodigo, FcMensaje = enviado.FcMensaje, FbSucces = false };
            return new RespuestaSp
            {
                FiCodigo = resp.FiCodigo,
                FcMensaje = "Usuario creado. Se enviará un correo con la contraseña cuando el correo esté configurado.",
                FbSucces = true,
                FjData = resp.FjData
            };
        }
        return resp;
    }

    public Task<RespuestaSp> UsuarioActivarAsync(int fiId, bool activo, string? ip, int fiActorId, CancellationToken ct = default) =>
        _repo.UsuarioActivarAsync(fiId, activo, ip, fiActorId, ct);

    /// <summary>Genera una clave nueva y se la envía por correo de bienvenida. Exige que el usuario tenga correo.
    /// Queda con fbDebeCambiarClave = 1. La clave no vuelve en la respuesta.</summary>
    public async Task<RespuestaSp> UsuarioRestablecerClaveAsync(int fiId, string? ip, int fiActorId, CancellationToken ct = default)
    {
        var obt = await _repo.UsuarioObtenerAsync(fiId, fiActorId, ct);
        if (!obt.FbSucces || obt.Datos.FirstOrDefault() is not { } u)
            return new RespuestaSp { FiCodigo = obt.FiCodigo, FcMensaje = obt.FcMensaje, FbSucces = false };
        if (string.IsNullOrWhiteSpace(u.FcCorreo))
            return Error(400, "El usuario no tiene correo. Edítelo y agregue su correo para enviarle la nueva contraseña.");

        var clave = SeguridadServicio.GenerarClaveAleatoria();
        var resp = await _repo.UsuarioClaveAsync(fiId, SeguridadServicio.HashClave(clave), ip, fiActorId, ct);
        if (!resp.FbSucces) return resp;

        var enviado = await _correosBienvenida.EncolarBienvenidaAsync(u.FcCorreo.Trim(), u.FcUsuario, u.FcNombre, clave, fiActorId, ct, u.FcActiveDirectory);
        if (!enviado.FbSucces)
            return Error(enviado.FiCodigo is >= 400 ? enviado.FiCodigo : 500,
                "La contraseña se restableció, pero no se pudo preparar el correo. Vuelva a restablecerla.");
        return new RespuestaSp
        {
            FiCodigo = 200,
            FcMensaje = "Contraseña restablecida. Se enviará un correo con la contraseña temporal.",
            FbSucces = true,
            FjData = resp.FjData
        };
    }

    private static string Unir(string? a, string b) => string.IsNullOrWhiteSpace(a) ? b : a + " " + b;

    private static string? TextoDe(string? fjData, string clave)
    {
        if (string.IsNullOrWhiteSpace(fjData)) return null;
        try
        {
            using var doc = System.Text.Json.JsonDocument.Parse(fjData);
            if (doc.RootElement.TryGetProperty(clave, out var el) && el.ValueKind == System.Text.Json.JsonValueKind.String)
                return el.GetString();
        }
        catch (System.Text.Json.JsonException) { }
        return null;
    }

    private static RespuestaSp Error(int codigo, string mensaje) => new() { FiCodigo = codigo, FcMensaje = mensaje, FbSucces = false };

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
}
