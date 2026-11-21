namespace FM.Programacion.Constantes;

/// <summary>Estados del presupuesto del proveedor externo (mig 117). Son del flujo, no catálogo.</summary>
public static class EstadosPresupuesto
{
    public const string Pendiente = "PENDIENTE";
    public const string Aprobado = "APROBADO";
    public const string Rechazado = "RECHAZADO";
}

/// <summary>Acciones del aprobador sobre un presupuesto pendiente (mig 118). Son del flujo, no catálogo.</summary>
public static class AccionesPresupuesto
{
    public const string Aprobar = "APROBAR";
    public const string Rechazar = "RECHAZAR";
    public const string Escalar = "ESCALAR";
}
