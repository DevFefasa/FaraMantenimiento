using System.Text.RegularExpressions;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Reportes;
using FM.OrigenDatos.Modelos.Tickets;
using FM.OrigenDatos.Repositorios;

namespace FM.Programacion.Servicios;

/// <summary>Dashboard de tiempos y línea de tiempo por ticket (etapa 2, punto 20).</summary>
public class TiempoServicio
{
    private const string ColorPorDefecto = "#6c757d";
    private static readonly Regex ColorHex = new("^#[0-9a-fA-F]{3,8}$", RegexOptions.Compiled);

    private readonly ReporteRepositorio _repo;
    private readonly TicketServicio _tickets;

    public TiempoServicio(ReporteRepositorio repo, TicketServicio tickets)
    {
        _repo = repo;
        _tickets = tickets;
    }

    /// <summary>Quien no puede ver todos los tickets recibe solo los que solicitó (REVISION M2).</summary>
    public async Task<DashboardTiemposResultado> ObtenerDashboardAsync(ReporteFiltroModelo filtro, int fiUsuarioId, CancellationToken ct = default)
    {
        var verTodos = await _tickets.PuedeVerTodosAsync(fiUsuarioId, ct);
        var (cab, cerrados, abiertos, etapas) = await _repo.DashboardTiemposAsync(
            ReporteServicio.NormalizarFiltro(filtro), fiUsuarioId, verTodos, ct);

        var r = new DashboardTiemposResultado { Cabecera = cab, FbVerTodos = verTodos, Etapas = etapas };
        if (!cab.FbSucces) return r;

        r.Resolucion = TiempoMatriz.Crear(cerrados, EjeCategoria, EjePrioridad, x => x.FnHorasResolucion);
        r.Cierre = TiempoMatriz.Crear(cerrados, EjeCategoria, EjePrioridad, x => x.FnHorasCierre);
        r.Abiertos = TiempoMatriz.Crear(abiertos, EjeCategoria, EjePrioridad, x => x.FnHorasAbierto);
        r.EstadoPorCategoria = TiempoMatriz.Crear(abiertos, EjeEstado, EjeCategoria, x => x.FnHorasAbierto);
        r.EstadoPorPrioridad = TiempoMatriz.Crear(abiertos, EjeEstado, EjePrioridad, x => x.FnHorasAbierto);
        r.MasAntiguo = abiertos.OrderBy(x => x.FdFechaIngreso).ThenBy(x => x.FiTicketId).FirstOrDefault();
        return r;
    }

    /// <summary>Etapas del ticket en orden, con la duración de cada una. Ignora filas sin cambio de estado.</summary>
    public static TicketLineaTiempo ConstruirLineaTiempo(TicketDetalleModelo ticket, IEnumerable<TicketEstadoHistorialModelo> historial, DateTime? ahora = null)
    {
        var fin = ahora ?? DateTime.Now;
        var cambios = historial
            .Where(h => !h.FiEstadoAnteriorId.HasValue || h.FiEstadoAnteriorId != h.FiEstadoId)
            .OrderBy(h => h.FdFecha).ThenBy(h => h.FiId)
            .ToList();

        var linea = new TicketLineaTiempo { FdIngreso = ticket.FdFechaIngreso, FbSinHistorial = cambios.Count == 0 };
        for (var i = 0; i < cambios.Count; i++)
        {
            var h = cambios[i];
            var ultima = i == cambios.Count - 1;
            var enCurso = ultima && !ticket.FbFinal;
            DateTime? hasta = !ultima ? cambios[i + 1].FdFecha : enCurso ? fin : null;
            linea.Etapas.Add(new TicketLineaTiempoEtapa
            {
                FcEstado = h.FcEstadoNombre ?? "",
                FcColor = ColorSeguro(h.FcEstadoColor),
                FcUsuario = h.FcUsuarioNombre ?? "Sistema",
                FdInicio = h.FdFecha,
                FdFin = enCurso ? null : hasta,
                FbEnCurso = enCurso,
                FnHoras = hasta.HasValue ? Horas(h.FdFecha, hasta.Value) : null
            });
        }

        var cierre = ticket.FbFinal ? cambios.LastOrDefault()?.FdFecha ?? ticket.FdCerrado : fin;
        linea.FnHorasTotal = cierre.HasValue ? Horas(ticket.FdFechaIngreso, cierre.Value) : null;
        return linea;
    }

    /// <summary>Duración legible: "45 min", "5 h 20 min", "3 d 4 h".</summary>
    public static string Duracion(decimal? horas)
    {
        if (!horas.HasValue) return "—";
        var minutos = (long)Math.Round(horas.Value * 60m, MidpointRounding.AwayFromZero);
        if (minutos <= 0) return horas.Value > 0 ? "< 1 min" : "0 min";
        if (minutos < 60) return $"{minutos} min";
        if (minutos < 1440) return minutos % 60 == 0 ? $"{minutos / 60} h" : $"{minutos / 60} h {minutos % 60} min";
        var restoHoras = minutos % 1440 / 60;
        return restoHoras == 0 ? $"{minutos / 1440} d" : $"{minutos / 1440} d {restoHoras} h";
    }

    public static string ColorSeguro(string? color) =>
        !string.IsNullOrWhiteSpace(color) && ColorHex.IsMatch(color) ? color : ColorPorDefecto;

    private static decimal Horas(DateTime desde, DateTime hasta) =>
        Math.Max(0m, (decimal)(hasta - desde).TotalHours);

    private static TiempoEje EjeCategoria(DashboardTiempoCerradoModelo x) => new(x.FiCategoriaId ?? 0, x.FcCategoriaNombre, x.FiCategoriaOrden ?? int.MaxValue, null);
    private static TiempoEje EjePrioridad(DashboardTiempoCerradoModelo x) => new(x.FiPrioridadId ?? 0, x.FcPrioridadNombre, x.FiPrioridadOrden ?? int.MaxValue, ColorSeguro(x.FcPrioridadColor));
    private static TiempoEje EjeCategoria(DashboardTiempoAbiertoModelo x) => new(x.FiCategoriaId ?? 0, x.FcCategoriaNombre, x.FiCategoriaOrden ?? int.MaxValue, null);
    private static TiempoEje EjePrioridad(DashboardTiempoAbiertoModelo x) => new(x.FiPrioridadId ?? 0, x.FcPrioridadNombre, x.FiPrioridadOrden ?? int.MaxValue, ColorSeguro(x.FcPrioridadColor));
    private static TiempoEje EjeEstado(DashboardTiempoAbiertoModelo x) => new(x.FiEstadoId, x.FcEstadoNombre, x.FiEstadoOrden, ColorSeguro(x.FcEstadoColor));
}

public sealed class DashboardTiemposResultado
{
    public RespuestaSp Cabecera { get; set; } = new();
    public bool FbVerTodos { get; set; }
    public TiempoMatriz Resolucion { get; set; } = new();
    public TiempoMatriz Cierre { get; set; } = new();
    public TiempoMatriz Abiertos { get; set; } = new();
    public TiempoMatriz EstadoPorCategoria { get; set; } = new();
    public TiempoMatriz EstadoPorPrioridad { get; set; } = new();
    public DashboardTiempoAbiertoModelo? MasAntiguo { get; set; }
    public List<DashboardTiempoEtapaModelo> Etapas { get; set; } = new();
}

public sealed record TiempoEje(int FiId, string FcNombre, int FiOrden, string? FcColor);

public sealed class TiempoEstadistica
{
    public int FiTickets { get; private init; }
    public decimal? FnMinimo { get; private init; }
    public decimal? FnPromedio { get; private init; }
    public decimal? FnMaximo { get; private init; }

    public static readonly TiempoEstadistica Vacia = new();

    public static TiempoEstadistica Calcular(IReadOnlyCollection<decimal> valores) =>
        valores.Count == 0
            ? Vacia
            : new TiempoEstadistica { FiTickets = valores.Count, FnMinimo = valores.Min(), FnPromedio = valores.Average(), FnMaximo = valores.Max() };
}

/// <summary>Matriz fila × columna. Los totales se calculan sobre los tickets, no promediando celdas.</summary>
public sealed class TiempoMatriz
{
    private readonly Dictionary<(int Fila, int Columna), TiempoEstadistica> _celdas = new();
    private readonly Dictionary<int, TiempoEstadistica> _totalFila = new();
    private readonly Dictionary<int, TiempoEstadistica> _totalColumna = new();

    public List<TiempoEje> Filas { get; private init; } = new();
    public List<TiempoEje> Columnas { get; private init; } = new();
    public TiempoEstadistica Total { get; private init; } = TiempoEstadistica.Vacia;

    public TiempoEstadistica Celda(int fila, int columna) => _celdas.GetValueOrDefault((fila, columna), TiempoEstadistica.Vacia);
    public TiempoEstadistica TotalFila(int fila) => _totalFila.GetValueOrDefault(fila, TiempoEstadistica.Vacia);
    public TiempoEstadistica TotalColumna(int columna) => _totalColumna.GetValueOrDefault(columna, TiempoEstadistica.Vacia);

    public static TiempoMatriz Crear<T>(IEnumerable<T> datos, Func<T, TiempoEje> fila, Func<T, TiempoEje> columna, Func<T, decimal?> valor)
    {
        var puntos = datos
            .Select(x => (Fila: fila(x), Columna: columna(x), Valor: valor(x)))
            .Where(x => x.Valor.HasValue)
            .Select(x => (x.Fila, x.Columna, Valor: x.Valor!.Value))
            .ToList();

        var m = new TiempoMatriz
        {
            Filas = puntos.Select(x => x.Fila).DistinctBy(x => x.FiId).OrderBy(x => x.FiOrden).ThenBy(x => x.FcNombre).ToList(),
            Columnas = puntos.Select(x => x.Columna).DistinctBy(x => x.FiId).OrderBy(x => x.FiOrden).ThenBy(x => x.FcNombre).ToList(),
            Total = TiempoEstadistica.Calcular(puntos.Select(x => x.Valor).ToList())
        };
        foreach (var g in puntos.GroupBy(x => (x.Fila.FiId, x.Columna.FiId)))
            m._celdas[g.Key] = TiempoEstadistica.Calcular(g.Select(x => x.Valor).ToList());
        foreach (var g in puntos.GroupBy(x => x.Fila.FiId))
            m._totalFila[g.Key] = TiempoEstadistica.Calcular(g.Select(x => x.Valor).ToList());
        foreach (var g in puntos.GroupBy(x => x.Columna.FiId))
            m._totalColumna[g.Key] = TiempoEstadistica.Calcular(g.Select(x => x.Valor).ToList());
        return m;
    }
}

public sealed class TicketLineaTiempo
{
    public DateTime FdIngreso { get; set; }
    public bool FbSinHistorial { get; set; }
    public decimal? FnHorasTotal { get; set; }
    public List<TicketLineaTiempoEtapa> Etapas { get; } = new();
}

public sealed class TicketLineaTiempoEtapa
{
    public string FcEstado { get; set; } = "";
    public string FcColor { get; set; } = "";
    public string FcUsuario { get; set; } = "";
    public DateTime FdInicio { get; set; }
    public DateTime? FdFin { get; set; }
    public bool FbEnCurso { get; set; }
    public decimal? FnHoras { get; set; }
}
