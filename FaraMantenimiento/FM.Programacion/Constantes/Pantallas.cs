namespace FM.Programacion.Constantes;

public static class Pantallas
{
    public const string Dashboard = "DASHBOARD";
    public const string TicketCrear = "TICKET_CREAR";
    public const string TicketMios = "TICKET_MIOS";
    public const string TicketBandeja = "TICKET_BANDEJA";
    public const string TicketAprobacion = "TICKET_APROBACION";
    public const string TicketTodos = "TICKET_TODOS";
    public const string Catalogos = "CATALOGOS";
    public const string Reportes = "REPORTES";
    public const string Seguridad = "SEGURIDAD";
    public const string Preventivos = "PREVENTIVOS";
    public const string Montacargas = "MONTACARGAS";
    public const string MontacargasGestion = "MONTACARGAS_GESTION";
    // Mig 155: revisa las solicitudes de montacargas y cambia su estado (rol MONTACARGAS_REVISOR y ADMIN).
    public const string MontacargasRevision = "MONTACARGAS_REVISION";
    // Mig 157: crear y administrar los usuarios del módulo (operadores y encargados). Rol MONTACARGAS_ADMIN y ADMIN.
    public const string MontacargasUsuarios = "MONTACARGAS_USUARIOS";
    // Mig 149 / punto 19: catálogo presupuesto anual (menú lo agrega el usuario en _Sidebar)
    public const string PresupuestoAnual = "PRESUPUESTO_ANUAL";
    public const string DashboardTiempos = "DASHBOARD_TIEMPOS";
    // Mig 172: acciones del detalle del ticket asignables por rol (no son opciones de menú).
    public const string TicketPresupuesto = "TICKET_PRESUPUESTO";
    public const string TicketMateriales = "TICKET_MATERIALES";

    public const string ClaimType = "permiso";

    /// <summary>Pantallas de gestión de tickets (ver o atender los de otros). Quien no tiene ninguna es solicitante,
    /// sea cual sea su rol (ej. MONTACARGAS con TICKET_CREAR y TICKET_MIOS).</summary>
    public static readonly IReadOnlyList<string> GestionTickets = new[] { TicketTodos, TicketBandeja, TicketAprobacion };

    /// <summary>Códigos referenciados en código; no se borran ni se les cambia el código.</summary>
    public static readonly IReadOnlyList<string> CodigosProtegidos = new[]
    {
        Dashboard, TicketCrear, TicketMios, TicketBandeja, TicketAprobacion, TicketTodos,
        Catalogos, Reportes, Seguridad, Preventivos, Montacargas, MontacargasGestion, MontacargasRevision, MontacargasUsuarios,
        PresupuestoAnual, DashboardTiempos, TicketPresupuesto, TicketMateriales
    };

    public static bool EsProtegida(string? fcCodigo) =>
        !string.IsNullOrWhiteSpace(fcCodigo) &&
        CodigosProtegidos.Contains(fcCodigo.Trim(), StringComparer.OrdinalIgnoreCase);

}
