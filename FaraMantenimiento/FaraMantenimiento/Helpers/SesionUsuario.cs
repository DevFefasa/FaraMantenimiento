using System.Security.Claims;
using FM.OrigenDatos.Modelos.Seguridad;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.Helpers;

/// <summary>Crea la sesión (cookie). Único lugar: lo usan el login normal y la entrada con biométricos.</summary>
public sealed class SesionUsuario
{
    private readonly SeguridadServicio _seguridad;

    public SesionUsuario(SeguridadServicio seguridad) => _seguridad = seguridad;

    /// <param name="esLocal">Entró por clave local o maestra (permite "Cambiar clave").</param>
    /// <param name="clavePropia">Se autenticó como sí mismo (clave propia, AD o biométrico); falso con clave maestra o temporal.</param>
    public async Task IniciarAsync(HttpContext http, UsuarioModelo usuario, bool recordar, bool esLocal, bool clavePropia)
    {
        var permisos = await _seguridad.PermisosUsuarioAsync(usuario.FiId);
        var claims = new List<Claim>
        {
            new(ClaimTypes.Name, usuario.FcUsuario),
            new(AppAccess.NombreClaim, usuario.FcNombre),
            new(ClaimTypes.Role, usuario.FcRolCodigo ?? ""),
            new(AppAccess.FiIdClaim, usuario.FiId.ToString()),
            new(AppAccess.RolIdClaim, usuario.FiRolId.ToString())
        };
        if (esLocal)
            claims.Add(new Claim(AppAccess.EsLocalClaim, "1"));
        if (clavePropia)
            claims.Add(new Claim(AppAccess.ClavePropiaClaim, "1"));
        if (!string.IsNullOrWhiteSpace(usuario.FcCorreo))
            claims.Add(new Claim(ClaimTypes.Email, usuario.FcCorreo));
        if (permisos.FbSucces)
        {
            foreach (var p in permisos.Datos)
                claims.Add(new Claim(AppAccess.PermisoClaim, p.FcPantalla));
        }

        var identity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        await http.SignInAsync(
            CookieAuthenticationDefaults.AuthenticationScheme,
            new ClaimsPrincipal(identity),
            new AuthenticationProperties
            {
                IsPersistent = recordar,
                ExpiresUtc = DateTimeOffset.UtcNow.AddHours(8)
            });
    }

    /// <summary>ReturnUrl solo si es local y no es de cuenta; si no, el inicio.</summary>
    public static string Destino(IUrlHelper url, string? returnUrl) =>
        !string.IsNullOrEmpty(returnUrl) && url.IsLocalUrl(returnUrl)
            && !returnUrl.StartsWith("/Account/", StringComparison.OrdinalIgnoreCase)
            ? returnUrl
            : url.Action("Index", "Home") ?? "/";
}
