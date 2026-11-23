using System.Text.Json;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Catalogos;
using FM.OrigenDatos.Modelos.Preventivos;
using FM.OrigenDatos.Repositorios;

namespace FM.Programacion.Servicios;

// Callers: PreventivosController, PreventivoTarea
// API: CRUD + carga anual (preview/confirm) vía PreventivoRepositorio
// Reglas reunión: repartir fechas del año, domingo→lunes, sin traslape activo/técnico mismo día.

public class PreventivoServicio
{
    private readonly PreventivoRepositorio _repo;

    public PreventivoServicio(PreventivoRepositorio repo) => _repo = repo;

    public Task<RespuestaSp<PlanPreventivoModelo>> ListarAsync(int? fiSucursalId = null, bool soloActivos = false, CancellationToken ct = default) =>
        _repo.ListarAsync(fiSucursalId, soloActivos, ct);

    public Task<PreventivoObtenerResultado> ObtenerAsync(int fiId, CancellationToken ct = default) =>
        _repo.ObtenerAsync(fiId, ct);

    public Task<RespuestaSp> GuardarAsync(
        int? fiId, string fcNombre, int? fiActivoId, int fiSucursalId, int? fiUbicacionId,
        int fiCategoriaId, int fiPrioridadId, string? fcDescripcion, int fiFrecuenciaDias,
        int fiVecesAnio, int fiDuracionDias, DateTime? fdFechaInicio, int? fiAnioPlan, string? fcPaquete,
        DateTime fdProximaFecha, int fiDiasAnticipacion, int? fiTecnicoId, int? fiProveedorId,
        int fiUsuarioId, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(fcNombre))
            return Task.FromResult(new RespuestaSp { FiCodigo = 400, FcMensaje = "El nombre es obligatorio", FbSucces = false });
        if (fiVecesAnio <= 0)
            return Task.FromResult(new RespuestaSp { FiCodigo = 400, FcMensaje = "Las veces al año deben ser mayor a cero", FbSucces = false });
        if (fiDuracionDias <= 0)
            return Task.FromResult(new RespuestaSp { FiCodigo = 400, FcMensaje = "La duración en días debe ser mayor a cero", FbSucces = false });
        var freq = fiFrecuenciaDias > 0 ? fiFrecuenciaDias : Math.Max(1, 365 / fiVecesAnio);
        if (fiDiasAnticipacion < 0)
            return Task.FromResult(new RespuestaSp { FiCodigo = 400, FcMensaje = "Los días de anticipación no son válidos", FbSucces = false });
        if (fiTecnicoId is > 0 && fiProveedorId is > 0)
            return Task.FromResult(new RespuestaSp { FiCodigo = 400, FcMensaje = "Indique técnico o proveedor, no ambos", FbSucces = false });

        return _repo.GuardarAsync(fiId, fcNombre.Trim(), fiActivoId, fiSucursalId, fiUbicacionId,
            fiCategoriaId, fiPrioridadId, fcDescripcion, freq, fiVecesAnio, fiDuracionDias,
            fdFechaInicio, fiAnioPlan, fcPaquete, fdProximaFecha, fiDiasAnticipacion,
            fiTecnicoId, fiProveedorId, fiUsuarioId, ct);
    }

    public Task<RespuestaSp> ActivarAsync(int fiId, bool fbActivo, int fiUsuarioId, CancellationToken ct = default) =>
        _repo.ActivarAsync(fiId, fbActivo, fiUsuarioId, ct);

    public Task<RespuestaSp<PreventivoCalendarioItemModelo>> CalendarioAsync(DateTime desde, DateTime hasta, CancellationToken ct = default) =>
        _repo.CalendarioAsync(desde, hasta, ct);

    public Task<RespuestaSp> GenerarTicketsAsync(int fiUsuarioId, DateTime? fdHoy = null, CancellationToken ct = default) =>
        _repo.GenerarTicketsAsync(fdHoy, fiUsuarioId, ct);

    public Task<(RespuestaSp Cabecera, CumplimientoPreventivoResumenModelo Resumen, List<CumplimientoPreventivoDetalleModelo> Detalle)> CumplimientoAsync(
        DateTime desde, DateTime hasta, int? fiSucursalId = null, CancellationToken ct = default) =>
        _repo.CumplimientoAsync(desde, hasta, fiSucursalId, ct);

    /// <summary>
    /// Vista previa del calendario anual: reparte fechas, pasa domingo a lunes y evita traslapes activo/técnico
    /// durante toda la duración de la visita (días seguidos).
    /// Si es paquete por categoría, una unidad por activo (mismo paquete, seguimiento separado).
    /// </summary>
    public async Task<(RespuestaSp Cabecera, List<PreventivoPreviewUnidadModelo> Unidades)> PreviewAnualAsync(
        int fiAnio, DateTime fdFechaInicio, int fiVecesAnio, int fiDuracionDias,
        int fiSucursalId, int fiCategoriaId, int? fiActivoId, bool fbPaqueteCategoria,
        string fcNombreBase, string? fcPaquete, int? fiTecnicoId,
        IReadOnlyList<CatalogoItemModelo> activos, CancellationToken ct = default)
    {
        if (fiAnio < 2000)
            return (new RespuestaSp { FiCodigo = 400, FcMensaje = "El año no es válido", FbSucces = false }, new());
        if (fiVecesAnio <= 0 || fiDuracionDias <= 0)
            return (new RespuestaSp { FiCodigo = 400, FcMensaje = "Veces al año y duración deben ser mayores a cero", FbSucces = false }, new());
        if (fiSucursalId <= 0 || fiCategoriaId <= 0)
            return (new RespuestaSp { FiCodigo = 400, FcMensaje = "Sucursal y categoría son obligatorias", FbSucces = false }, new());

        var duracion = Math.Max(1, fiDuracionDias);
        var inicio = fdFechaInicio.Date;
        if (inicio.Year != fiAnio)
            inicio = new DateTime(fiAnio, Math.Clamp(inicio.Month, 1, 12), Math.Min(inicio.Day, DateTime.DaysInMonth(fiAnio, Math.Clamp(inicio.Month, 1, 12))));
        var finAnio = new DateTime(fiAnio, 12, 31);
        if (inicio > finAnio)
            return (new RespuestaSp { FiCodigo = 400, FcMensaje = "La fecha de inicio supera el año del plan", FbSucces = false }, new());

        var unidadesSrc = new List<(int? ActivoId, string? ActivoNombre, int? UbicacionId, string Nombre)>();
        if (fbPaqueteCategoria)
        {
            var lista = activos.Where(a => a.FiSucursalId == fiSucursalId
                && a.FiCategoriaId == fiCategoriaId).ToList();
            if (lista.Count == 0)
                return (new RespuestaSp { FiCodigo = 400, FcMensaje = "No hay activos de esa categoría en la sucursal para armar el paquete", FbSucces = false }, new());
            var pq = string.IsNullOrWhiteSpace(fcPaquete) ? (fcNombreBase?.Trim() ?? "Paquete") : fcPaquete.Trim();
            foreach (var a in lista)
                unidadesSrc.Add((a.FiId, a.FcNombre, a.FiUbicacionId, $"{pq} — {a.FcNombre}"));
        }
        else
        {
            var nom = string.IsNullOrWhiteSpace(fcNombreBase) ? "Preventivo" : fcNombreBase.Trim();
            string? actNom = null;
            int? ubi = null;
            if (fiActivoId is > 0)
            {
                var a = activos.FirstOrDefault(x => x.FiId == fiActivoId);
                actNom = a?.FcNombre;
                ubi = a?.FiUbicacionId;
                if (!string.IsNullOrWhiteSpace(actNom) && !nom.Contains(actNom, StringComparison.OrdinalIgnoreCase))
                    nom = $"{nom} — {actNom}";
            }
            unidadesSrc.Add((fiActivoId is > 0 ? fiActivoId : null, actNom, ubi, nom));
        }

        var ocup = await _repo.FechasOcupadasAsync(fiAnio, fiSucursalId, ct);
        if (!ocup.FbSucces)
            return (ocup, new());

        // El SP (mig 127) ya entrega un día por fila de la visita; se marcan igual al colocar.
        var ocupadas = new HashSet<string>(StringComparer.Ordinal);
        foreach (var o in ocup.Datos)
            MarcarOcupacion(ocupadas, o.FdFecha.Date, 1, o.FiActivoId, o.FiTecnicoId);

        var diasRestantes = Math.Max(1, (finAnio - inicio).Days);
        var paso = Math.Max(1, diasRestantes / fiVecesAnio);
        var resultado = new List<PreventivoPreviewUnidadModelo>();

        foreach (var u in unidadesSrc)
        {
            var fechas = new List<DateTime>();
            var avisos = new List<string>();
            for (var i = 0; i < fiVecesAnio; i++)
            {
                var d = inicio.AddDays(i * paso);
                if (d > finAnio) break;
                var (ajustada, avisosFecha) = AjustarFecha(d, finAnio, u.ActivoId, fiTecnicoId, duracion, ocupadas);
                if (ajustada == null)
                {
                    avisos.Add($"No se pudo ubicar la visita {i + 1} sin traslape antes del 31/12.");
                    continue;
                }
                fechas.Add(ajustada.Value);
                avisos.AddRange(avisosFecha);
                MarcarOcupacion(ocupadas, ajustada.Value, duracion, u.ActivoId, fiTecnicoId);
            }

            resultado.Add(new PreventivoPreviewUnidadModelo
            {
                FiActivoId = u.ActivoId,
                FcActivoNombre = u.ActivoNombre,
                FiUbicacionId = u.UbicacionId,
                FcNombre = u.Nombre,
                Fechas = fechas,
                Avisos = avisos.Distinct().ToList()
            });
        }

        return (new RespuestaSp { FiCodigo = 200, FcMensaje = "Vista previa lista", FbSucces = true }, resultado);
    }

    public async Task<RespuestaSp> ConfirmarAnualAsync(
        int fiAnio, DateTime fdFechaInicio, int fiVecesAnio, int fiDuracionDias, int fiDiasAnticipacion,
        int fiSucursalId, int fiCategoriaId, int fiPrioridadId, string? fcDescripcion, string? fcPaquete,
        int? fiTecnicoId, int? fiProveedorId,
        IReadOnlyList<PreventivoPreviewUnidadModelo> unidades, int fiUsuarioId, CancellationToken ct = default)
    {
        if (unidades == null || unidades.Count == 0 || unidades.All(u => u.Fechas.Count == 0))
            return new RespuestaSp { FiCodigo = 400, FcMensaje = "Genere la vista previa antes de confirmar", FbSucces = false };

        var planes = unidades.Where(u => u.Fechas.Count > 0).Select(u => new Dictionary<string, object?>
        {
            ["n"] = u.FcNombre,
            ["a"] = u.FiActivoId,
            ["s"] = fiSucursalId,
            ["u"] = u.FiUbicacionId,
            ["c"] = fiCategoriaId,
            ["p"] = fiPrioridadId,
            ["d"] = fcDescripcion,
            ["v"] = fiVecesAnio,
            ["du"] = fiDuracionDias,
            ["fi"] = fdFechaInicio.ToString("yyyy-MM-dd"),
            ["an"] = fiAnio,
            ["pq"] = fcPaquete,
            ["t"] = fiTecnicoId,
            ["pr"] = fiProveedorId,
            ["ant"] = fiDiasAnticipacion,
            ["fechas"] = u.Fechas.Select(f => f.ToString("yyyy-MM-dd")).ToList()
        }).ToList();

        var json = JsonSerializer.Serialize(planes);
        return await _repo.ConfirmarAnualAsync(json, fiUsuarioId, ct);
    }

    /// <summary>Busca el primer día de inicio libre donde caben <paramref name="fiDuracionDias"/> días seguidos sin traslape.</summary>
    private static (DateTime? Fecha, List<string> Avisos) AjustarFecha(
        DateTime propuesta, DateTime finAnio, int? fiActivoId, int? fiTecnicoId, int fiDuracionDias, HashSet<string> ocupadas)
    {
        var avisos = new List<string>();
        var dur = Math.Max(1, fiDuracionDias);
        var d = propuesta.Date;
        for (var intento = 0; intento < 90; intento++)
        {
            if (d > finAnio) return (null, avisos);
            if (d.DayOfWeek == DayOfWeek.Sunday)
            {
                avisos.Add($"{propuesta:dd/MM}: domingo → lunes");
                d = d.AddDays(1);
                continue;
            }
            if (d.AddDays(dur - 1) > finAnio)
            {
                avisos.Add($"{d:dd/MM}: la visita de {dur} día(s) no cabe en el año");
                return (null, avisos);
            }
            if (!RangoLibre(d, dur, fiActivoId, fiTecnicoId, ocupadas))
            {
                avisos.Add($"{d:dd/MM}: traslape en los {dur} día(s) → día siguiente");
                d = d.AddDays(1);
                continue;
            }
            return (d, avisos);
        }
        return (null, avisos);
    }

    private static bool RangoLibre(DateTime inicio, int duracion, int? fiActivoId, int? fiTecnicoId, HashSet<string> ocupadas)
    {
        for (var i = 0; i < duracion; i++)
        {
            var dia = inicio.AddDays(i);
            if (fiActivoId is > 0 && ocupadas.Contains($"A:{fiActivoId}:{dia:yyyy-MM-dd}"))
                return false;
            if (fiTecnicoId is > 0 && ocupadas.Contains($"T:{fiTecnicoId}:{dia:yyyy-MM-dd}"))
                return false;
        }
        return true;
    }

    private static void MarcarOcupacion(HashSet<string> ocupadas, DateTime inicio, int duracion, int? fiActivoId, int? fiTecnicoId)
    {
        var dur = Math.Max(1, duracion);
        for (var i = 0; i < dur; i++)
        {
            var dia = inicio.AddDays(i);
            if (fiActivoId is > 0)
                ocupadas.Add($"A:{fiActivoId}:{dia:yyyy-MM-dd}");
            if (fiTecnicoId is > 0)
                ocupadas.Add($"T:{fiTecnicoId}:{dia:yyyy-MM-dd}");
        }
    }
}
