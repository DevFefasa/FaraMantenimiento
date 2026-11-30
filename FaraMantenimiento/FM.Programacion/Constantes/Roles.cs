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

    /// <summary>Roles que trabajan en una sucursal: sin ella no se puede guardar el usuario.</summary>
    public static readonly string[] RequierenSucursal = { Solicitante, Montacargas, MontacargasRevisor };
}
