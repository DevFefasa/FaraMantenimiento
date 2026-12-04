namespace FM.Programacion.Opciones;

/// <summary>Sección "Fido2" de appsettings. Sin dominio u orígenes, los biométricos quedan deshabilitados.</summary>
public class WebAuthnOptions
{
    public const string Seccion = "Fido2";

    /// <summary>Dominio sin esquema ni puerto (ej. mantenimiento.empresa.hn).</summary>
    public string ServerDomain { get; set; } = "";
    public string ServerName { get; set; } = "FarajFix";
    /// <summary>Orígenes completos permitidos (ej. https://mantenimiento.empresa.hn).</summary>
    public List<string> Origins { get; set; } = new();

    public bool Habilitado => !string.IsNullOrWhiteSpace(ServerDomain) && Origins.Any(o => !string.IsNullOrWhiteSpace(o));
}
