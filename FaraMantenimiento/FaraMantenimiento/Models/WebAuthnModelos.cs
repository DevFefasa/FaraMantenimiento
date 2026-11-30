using System.Text.Json;

namespace FaraMantenimiento.Models;

public class WebAuthnRegistroInicio
{
    public string? NombreDispositivo { get; set; }
}

public class WebAuthnRespuesta
{
    public string? RetoId { get; set; }
    public JsonElement Respuesta { get; set; }
    /// <summary>Solo al entrar.</summary>
    public bool Recordar { get; set; }
    public string? ReturnUrl { get; set; }
}
