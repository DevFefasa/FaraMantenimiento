using System.Security.Claims;
using FM.Programacion.Constantes;

namespace FaraMantenimiento.Helpers;

public static class AppAccess
{
    public const string PermisoClaim = Pantallas.ClaimType;
    public const string NombreClaim = "nombre";
    public const string FiIdClaim = "fiId";
    public const string RolIdClaim = "fiRolId";
    public const string EsLocalClaim = "esLocal";

    /// <summary>La sesión se inició con clave propia, AD o biométrico. Nunca con la clave maestra ni con una temporal.
    /// Sin este claim no se puede registrar un biométrico.</summary>
    public const string ClavePropiaClaim = "clavePropia";

    /// <summary>Política de rate limiting para login y cambio de clave.</summary>
    public const string PoliticaLogin = "login";

    /// <summary>Pedir el reto del biométrico: límite aparte, para que cada entrada cuente como un solo intento de login.</summary>
    public const string PoliticaReto = "login-reto";

    // El rol y los permisos los refresca PermisosClaimsTransformation en cada petición.
    public static bool TienePermiso(ClaimsPrincipal user, string pantalla) =>
        user.Identity?.IsAuthenticated == true &&
        (user.IsInRole(Roles.Admin) ||
         user.HasClaim(PermisoClaim, pantalla));

    /// <summary>¿Es personal que gestiona tickets? Se decide por permiso (Pantallas.GestionTickets) y no por el nombre del rol.
    /// Quien no los gestiona es solicitante: no ve "Asignados a mí" ni el campo Activo.</summary>
    public static bool GestionaTickets(ClaimsPrincipal user) =>
        Pantallas.GestionTickets.Any(p => TienePermiso(user, p));

    /// <summary>¿Ve costos, materiales y presupuestos, y busca en SAP? Quien gestiona tickets y quien puede registrar
    /// presupuesto o materiales (mig 172): sin verlos no podría usar esos formularios.</summary>
    public static bool VeCostos(ClaimsPrincipal user) =>
        GestionaTickets(user)
        || TienePermiso(user, Pantallas.TicketPresupuesto)
        || TienePermiso(user, Pantallas.TicketMateriales);

    public static int? UsuarioId(ClaimsPrincipal user) =>
        int.TryParse(user.FindFirstValue(FiIdClaim), out var id) ? id : null;

    /// <summary>Permisos (pantallas) vigentes del usuario.</summary>
    public static IReadOnlyCollection<string> Permisos(ClaimsPrincipal user) =>
        user.FindAll(PermisoClaim).Select(c => c.Value).ToArray();
}
