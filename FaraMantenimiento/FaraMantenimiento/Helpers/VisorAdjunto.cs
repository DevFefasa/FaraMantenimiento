namespace FaraMantenimiento.Helpers;

public static class VisorAdjunto
{
    /// <summary>Tipo para fara-visor.js, por extensión igual que la descarga; null = archivo que se descarga (PDF, Word…).</summary>
    public static string? Tipo(string? nombre) => Path.GetExtension(nombre ?? "").ToLowerInvariant() switch
    {
        ".jpg" or ".jpeg" or ".png" or ".gif" or ".webp" => "imagen",
        ".mp4" or ".mov" or ".webm" => "video",
        _ => null
    };
}
