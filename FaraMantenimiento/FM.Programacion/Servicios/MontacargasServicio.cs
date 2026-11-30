using System.Globalization;
using System.Text;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Montacargas;
using FM.OrigenDatos.Repositorios;
using Microsoft.AspNetCore.Http;

namespace FM.Programacion.Servicios;

// Callers: MontacargasController
// API: equipos (listar/obtener/guardar/activar), opciones, registros (guardar + ticket automático, listar, obtener)
// Reglas: validaciones por tipo de registro; una falla genera ticket (categoría MONTACARGAS) con las fotos adjuntas.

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

/// <summary>Resultado de guardar un registro: respuesta del SP + ticket generado (si aplica).</summary>
public class MontacargasGuardarResultado
{
    public RespuestaSp Respuesta { get; set; } = new();
    public int RegistroId { get; set; }
    public int? TicketId { get; set; }
    public string? Aviso { get; set; }
}

public class MontacargasServicio
{
    private readonly MontacargasRepositorio _repo;
    private readonly TicketServicio _tickets;
    private readonly CatalogoServicio _catalogos;

    public MontacargasServicio(MontacargasRepositorio repo, TicketServicio tickets, CatalogoServicio catalogos)
    {
        _repo = repo;
        _tickets = tickets;
        _catalogos = catalogos;
    }

    // ================= Equipos =================

    public Task<RespuestaSp<MontacargasModelo>> ListarAsync(int? fiSucursalId = null, bool soloActivos = false, CancellationToken ct = default) =>
        _repo.ListarAsync(fiSucursalId, soloActivos, ct);

    public async Task<MontacargasModelo?> ObtenerAsync(int fiId, CancellationToken ct = default)
    {
        var r = await _repo.ObtenerAsync(fiId, ct);
        return r.FbSucces ? r.Datos.FirstOrDefault() : null;
    }

    public Task<RespuestaSp> GuardarAsync(int? fiId, string? fcCodigo, string? fcNombre, int fiSucursalId, int? fiUbicacionId,
        int? fiActivoId, string? fcMarca, string? fcModelo, decimal? fnHorometro, int fiUsuarioId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(fcCodigo) || string.IsNullOrWhiteSpace(fcNombre))
            return Task.FromResult(Error(400, "El código y el nombre son obligatorios"));
        if (fiSucursalId <= 0)
            return Task.FromResult(Error(400, "La sucursal es obligatoria"));
        return _repo.GuardarAsync(fiId, fcCodigo.Trim(), fcNombre.Trim(), fiSucursalId, fiUbicacionId, fiActivoId,
            fcMarca, fcModelo, fnHorometro ?? 0, fiUsuarioId, ct);
    }

    public Task<RespuestaSp> ActivarAsync(int fiId, bool activo, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.ActivarAsync(fiId, activo, fiUsuarioId, ct);

    public async Task<List<MontacargasOpcionModelo>> OpcionesAsync(CancellationToken ct = default)
    {
        var r = await _repo.OpcionesAsync(ct);
        return r.FbSucces ? r.Datos : new();
    }

    // ================= Registros =================

    public Task<RespuestaSp<MontacargasRegistroListaModelo>> RegistroListarAsync(DateTime? desde, DateTime? hasta, int? fiSucursalId,
        int? fiMontacargasId, string? fcTipo, int? fiUsuarioId, CancellationToken ct = default) =>
        _repo.RegistroListarAsync(desde, hasta, fiSucursalId, fiMontacargasId, fcTipo, fiUsuarioId, ct);

    public Task<MontacargasRegistroObtenerResultado> RegistroObtenerAsync(int fiId, CancellationToken ct = default) =>
        _repo.RegistroObtenerAsync(fiId, ct);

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
