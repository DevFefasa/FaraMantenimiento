using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.Extensions.Options;

namespace FM.OrigenDatos.Api;

/// <summary>API-GestionUsuarios-FF (hub de usuarios del Portal FEFASA). Sin credenciales en configuración.</summary>
public class UsuariosHubOptions
{
    public const string Section = "UsuariosApi";
    /// <summary>Vacío = sesión compartida con el portal deshabilitada.</summary>
    public string BaseUrl { get; set; } = "";
    /// <summary>Código que se envía como "aplicacion" al iniciar sesión.</summary>
    public string Aplicacion { get; set; } = "FARAFIX";
    /// <summary>Código de FaraFix en la tabla plataformas del hub (de ahí sale el rol).</summary>
    public string CodigoPlataforma { get; set; } = "farafix";
}

public sealed class PerfilHub
{
    public int IdUsuario { get; set; }
    public string NombreUsuario { get; set; } = "";
    public string? UsernameActiveDirectory { get; set; }
    public bool Activo { get; set; }
    public bool RequiereCambioClave { get; set; }
}

public sealed class ResultadoPerfilHub
{
    public PerfilHub? Perfil { get; init; }
    /// <summary>La API rechazó el token (401/403): hay que borrar fefasa_sso.</summary>
    public bool TokenInvalido { get; init; }
    /// <summary>API caída, timeout o 5xx: no se sabe si el token sirve; la cookie se conserva.</summary>
    public bool ServicioNoDisponible { get; init; }

    public static ResultadoPerfilHub Invalido => new() { TokenInvalido = true };
    public static ResultadoPerfilHub NoDisponible => new() { ServicioNoDisponible = true };
}

public sealed class TokenHub
{
    public string Token { get; init; } = "";
    public int Minutos { get; init; }
}

public interface IUsuariosHubApi
{
    bool Habilitado { get; }
    /// <summary>JWT del hub con las mismas credenciales; null si falla (no interrumpe el login de FaraFix).</summary>
    Task<TokenHub?> IniciarSesionAsync(string usuario, string clave, CancellationToken ct = default);
    /// <summary>Perfil de quien envía el token. TokenInvalido solo con 401/403; caída, timeout o 5xx = NoDisponible.</summary>
    Task<ResultadoPerfilHub> PerfilAsync(string token, CancellationToken ct = default);
    /// <summary>Rol del usuario en FaraFix según el hub; null si no tiene acceso o el token no sirve.</summary>
    Task<string?> RolPlataformaAsync(string token, CancellationToken ct = default);
}

public sealed class UsuariosHubApi : IUsuariosHubApi
{
    private static readonly JsonSerializerOptions JsonOpts = new() { PropertyNameCaseInsensitive = true };

    private readonly IHttpClientFactory _http;
    private readonly UsuariosHubOptions _options;

    public UsuariosHubApi(IHttpClientFactory http, IOptions<UsuariosHubOptions> options)
    {
        _http = http;
        _options = options.Value;
    }

    public bool Habilitado => !string.IsNullOrWhiteSpace(_options.BaseUrl);

    public async Task<TokenHub?> IniciarSesionAsync(string usuario, string clave, CancellationToken ct = default)
    {
        if (!Habilitado || string.IsNullOrWhiteSpace(usuario) || string.IsNullOrEmpty(clave)) return null;
        try
        {
            using var resp = await Cliente().PostAsJsonAsync("api/autenticacion/iniciar-sesion",
                new { nombreUsuario = usuario.Trim(), clave, aplicacion = _options.Aplicacion }, ct);
            if (!resp.IsSuccessStatusCode) return null;
            var cuerpo = await resp.Content.ReadFromJsonAsync<LoginPayload>(JsonOpts, ct);
            if (cuerpo is not { Ok: true } || string.IsNullOrWhiteSpace(cuerpo.Token)) return null;
            return new TokenHub { Token = cuerpo.Token!, Minutos = cuerpo.MinutosExpiracion > 0 ? cuerpo.MinutosExpiracion : 60 };
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or JsonException)
        {
            return null;
        }
    }

    public async Task<ResultadoPerfilHub> PerfilAsync(string token, CancellationToken ct = default)
    {
        if (!Habilitado) return ResultadoPerfilHub.NoDisponible;
        if (string.IsNullOrWhiteSpace(token)) return ResultadoPerfilHub.Invalido;
        try
        {
            using var resp = await Cliente().SendAsync(ConToken(HttpMethod.Get, "api/autenticacion/perfil", token), ct);
            // Solo el rechazo del token cuenta como inválido; 5xx u otros códigos = servicio con problemas.
            if (resp.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden) return ResultadoPerfilHub.Invalido;
            if (!resp.IsSuccessStatusCode) return ResultadoPerfilHub.NoDisponible;
            var cuerpo = await resp.Content.ReadFromJsonAsync<Envoltura<PerfilHub>>(JsonOpts, ct);
            return cuerpo is { Ok: true, Data: not null }
                ? new ResultadoPerfilHub { Perfil = cuerpo.Data }
                : ResultadoPerfilHub.NoDisponible;
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or JsonException)
        {
            // Red caída, timeout o respuesta ilegible: no se toca la cookie.
            return ResultadoPerfilHub.NoDisponible;
        }
    }

    public async Task<string?> RolPlataformaAsync(string token, CancellationToken ct = default)
    {
        if (!Habilitado || string.IsNullOrWhiteSpace(token)) return null;
        try
        {
            using var resp = await Cliente().SendAsync(ConToken(HttpMethod.Get, "api/autenticacion/mis-plataformas", token), ct);
            // 401 token inválido, 403 debe cambiar su clave en el portal.
            if (resp.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden || !resp.IsSuccessStatusCode) return null;
            var cuerpo = await resp.Content.ReadFromJsonAsync<Envoltura<List<PlataformaPayload>>>(JsonOpts, ct);
            var rol = cuerpo?.Data?.FirstOrDefault(p =>
                string.Equals(p.Codigo, _options.CodigoPlataforma, StringComparison.OrdinalIgnoreCase))?.Rol;
            return string.IsNullOrWhiteSpace(rol) ? null : rol.Trim();
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or JsonException)
        {
            return null;
        }
    }

    private HttpClient Cliente() => _http.CreateClient("UsuariosApi");

    private static HttpRequestMessage ConToken(HttpMethod metodo, string ruta, string token)
    {
        var req = new HttpRequestMessage(metodo, ruta);
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return req;
    }

    private sealed class LoginPayload
    {
        public bool Ok { get; set; }
        public string? Token { get; set; }
        public int MinutosExpiracion { get; set; }
    }

    private sealed class Envoltura<T>
    {
        public bool Ok { get; set; }
        public T? Data { get; set; }
    }

    private sealed class PlataformaPayload
    {
        public string Codigo { get; set; } = "";
        public string Rol { get; set; } = "";
    }
}
