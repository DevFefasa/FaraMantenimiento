using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace FaraMantenimiento.Helpers;

/// <summary>Una sesión iniciada con clave maestra o temporal solo puede cambiar su clave o salir.</summary>
public sealed class ClavePropiaFilter : IAuthorizationFilter
{
    public void OnAuthorization(AuthorizationFilterContext context)
    {
        var user = context.HttpContext.User;
        if (user.Identity?.IsAuthenticated != true
            || !user.HasClaim(AppAccess.EsLocalClaim, "1")
            || user.HasClaim(AppAccess.ClavePropiaClaim, "1"))
            return;

        var controlador = context.RouteData.Values["controller"]?.ToString();
        if (string.Equals(controlador, "Account", StringComparison.OrdinalIgnoreCase)) return;

        context.Result = new RedirectToActionResult("CambiarClave", "Account", null);
    }
}
