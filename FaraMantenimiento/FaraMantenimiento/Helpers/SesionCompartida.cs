namespace FaraMantenimiento.Helpers;

/// <summary>
/// Cookie JWT compartida con el Portal FEFASA y los demás módulos (mismo host, distinto puerto).
/// Mismas opciones que PortalFefasa/Services/SesionCompartida.cs. El token nunca se escribe en logs.
/// </summary>
public static class SesionCompartida
{
    public const string NombreCookie = "fefasa_sso";

    public static void Guardar(HttpResponse response, string token, int minutos)
    {
        if (string.IsNullOrWhiteSpace(token) || minutos <= 0) return;
        response.Cookies.Append(NombreCookie, token, new CookieOptions
        {
            HttpOnly = true,
            SameSite = SameSiteMode.Lax,
            Path = "/",
            Secure = response.HttpContext.Request.IsHttps,
            Expires = DateTimeOffset.UtcNow.AddMinutes(minutos)
        });
    }

    public static string? Leer(HttpRequest request) =>
        request.Cookies.TryGetValue(NombreCookie, out var valor) && !string.IsNullOrWhiteSpace(valor) ? valor : null;

    public static void Borrar(HttpResponse response)
    {
        if (!response.HttpContext.Request.Cookies.ContainsKey(NombreCookie)) return;
        response.Cookies.Delete(NombreCookie, new CookieOptions
        {
            Path = "/",
            Secure = response.HttpContext.Request.IsHttps,
            SameSite = SameSiteMode.Lax,
            HttpOnly = true
        });
    }
}
