using System.Collections.Concurrent;
using System.Security.Claims;

namespace FaraMantenimiento.Helpers;

/// <summary>Un usuario con actividad reciente (última petición o pulso de la página abierta).</summary>
public sealed record UsuarioConectado(int FiId, string Nombre, string Usuario, string Rol, bool EsMovil, string? Ip, DateTime Ultimo);

/// <summary>
/// Quién está conectado en este momento, en memoria (sin BD). Cada petición autenticada y el pulso de
/// wwwroot/js/fara-conectados.js (cada minuto con la pestaña visible) actualizan la hora; se considera
/// conectado quien tuvo actividad en los últimos <see cref="Ventana"/>. Al reciclar el pool la lista se
/// vuelve a llenar sola en el siguiente minuto.
/// </summary>
public sealed class UsuariosConectados
{
    public static readonly TimeSpan Ventana = TimeSpan.FromMinutes(3);
    private readonly ConcurrentDictionary<int, UsuarioConectado> _usuarios = new();

    public void Registrar(HttpContext ctx)
    {
        var user = ctx.User;
        var id = AppAccess.UsuarioId(user);
        if (id is not > 0) return;

        var nombre = user.FindFirst(AppAccess.NombreClaim)?.Value ?? user.Identity?.Name ?? "";
        var agente = ctx.Request.Headers.UserAgent.ToString();
        var esMovil = agente.Contains("Mobi", StringComparison.OrdinalIgnoreCase)
                      || agente.Contains("Android", StringComparison.OrdinalIgnoreCase);
        _usuarios[id.Value] = new UsuarioConectado(id.Value, nombre, user.Identity?.Name ?? "",
            user.FindFirst(ClaimTypes.Role)?.Value ?? "", esMovil,
            ctx.Connection.RemoteIpAddress?.ToString(), DateTime.Now);
    }

    public void Quitar(int? fiId)
    {
        if (fiId is > 0) _usuarios.TryRemove(fiId.Value, out _);
    }

    public List<UsuarioConectado> Listar()
    {
        var limite = DateTime.Now - Ventana;
        foreach (var u in _usuarios.Values.Where(u => u.Ultimo < limite))
            _usuarios.TryRemove(new KeyValuePair<int, UsuarioConectado>(u.FiId, u));
        return _usuarios.Values.Where(u => u.Ultimo >= limite)
            .OrderBy(u => u.Nombre, StringComparer.CurrentCultureIgnoreCase).ToList();
    }
}
