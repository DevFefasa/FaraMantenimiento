namespace FM.Programacion.Constantes;

public static class Roles
{
    public const string Admin = "ADMIN";
    public const string Solicitante = "SOLICITANTE";
    public const string Mantenimiento = "MANTENIMIENTO";
    public const string Jefatura = "JEFATURA";
    public const string Gerencia = "GERENCIA";
    public const string Montacargas = "MONTACARGAS";
    public const string MontacargasRevisor = "MONTACARGAS_REVISOR";

    /// <summary>Roles que trabajan en una sucursal: sin ella no se puede guardar el usuario.
    /// El encargado de montacargas puede elegir a propósito "Todas las sucursales" (ver TodasLasSucursales).</summary>
    public static readonly string[] RequierenSucursal = { Solicitante, Montacargas, MontacargasRevisor };

    /// <summary>Valor del combo "Todas las sucursales" (mig 163). Solo para MONTACARGAS_REVISOR: se guarda como NULL
    /// y el encargado ve las solicitudes y registros de todas las sucursales (ej. el taller).</summary>
    public const int TodasLasSucursales = 0;

    public static bool PuedeTenerTodasLasSucursales(string? fcRolCodigo) =>
        string.Equals(fcRolCodigo, MontacargasRevisor, StringComparison.OrdinalIgnoreCase);
}
