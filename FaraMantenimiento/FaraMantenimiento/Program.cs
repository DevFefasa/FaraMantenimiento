using System.Threading.RateLimiting;
using FaraMantenimiento.Helpers;
using FM.Programacion.Dependencia;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.DataProtection;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllersWithViews(o => o.Filters.Add<ClavePropiaFilter>());
builder.Services.AddMemoryCache();
builder.Services.AddHttpContextAccessor();
builder.Services.AddProgramacion(builder.Configuration);
builder.Services.AddScoped<SesionUsuario>();
builder.Services.AddSingleton<UsuariosConectados>();
// Tiempo real de tickets (Hubs/TicketsHub). TicketServicio avisa por INotificadorTickets.
builder.Services.AddSignalR();
builder.Services.AddSingleton<FM.Programacion.Servicios.Tickets.INotificadorTickets, FaraMantenimiento.Hubs.NotificadorTicketsSignalR>();

// En servidor la cookie solo viaja por HTTPS. Auth:PermitirCookieHttp = true solo si aún no hay HTTPS (no recomendado).
var permitirHttp = builder.Environment.IsDevelopment() || builder.Configuration.GetValue<bool>("Auth:PermitirCookieHttp");

builder.Services
    .AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(options =>
    {
        options.LoginPath = "/Account/Login";
        options.LogoutPath = "/Account/Logout";
        options.AccessDeniedPath = "/Account/AccessDenied";
        options.SlidingExpiration = true;
        options.ExpireTimeSpan = TimeSpan.FromHours(8);
        options.Cookie.Name = Program.NombreCookie;
        options.Cookie.HttpOnly = true;
        options.Cookie.SameSite = SameSiteMode.Lax;
        options.Cookie.SecurePolicy = permitirHttp ? CookieSecurePolicy.SameAsRequest : CookieSecurePolicy.Always;
        // El pulso de "conectados" (cada minuto) y la conexión de tiempo real no deben mantener viva la sesión por sí solos.
        options.Events.OnCheckSlidingExpiration = ctx =>
        {
            if (ctx.HttpContext.Request.Path.StartsWithSegments("/Conectados/Pulso", StringComparison.OrdinalIgnoreCase)
                || ctx.HttpContext.Request.Path.StartsWithSegments(FaraMantenimiento.Hubs.TicketsHub.Ruta, StringComparison.OrdinalIgnoreCase))
                ctx.ShouldRenew = false;
            return Task.CompletedTask;
        };
    });

builder.Services.AddAuthorization();
builder.Services.AddScoped<IClaimsTransformation, PermisosClaimsTransformation>();
// Llaves de cifrado de cookies en disco: si IIS recicla el pool, las sesiones y formularios abiertos siguen siendo válidos.
// En servidor: DataProtection__RutaClaves (ej. C:\documentosAdjuntos\FarajFix\claves), distinta por sitio.
var rutaClaves = builder.Configuration["DataProtection:RutaClaves"];
if (string.IsNullOrWhiteSpace(rutaClaves))
    rutaClaves = Path.Combine(builder.Environment.ContentRootPath, "App_Data", "claves");
var dataProtection = builder.Services.AddDataProtection().SetApplicationName("FarajFix");
string? avisoClaves = null;
try
{
    // Si el pool no puede escribir en la carpeta, todas las páginas darían HTTP 500: se prueba antes de usarla.
    Directory.CreateDirectory(rutaClaves);
    var prueba = Path.Combine(rutaClaves, ".prueba-escritura");
    File.WriteAllText(prueba, "");
    File.Delete(prueba);
    dataProtection.PersistKeysToFileSystem(new DirectoryInfo(rutaClaves));
}
catch (Exception ex) when (ex is UnauthorizedAccessException or IOException)
{
    avisoClaves = $"No se puede escribir en '{rutaClaves}' ({ex.Message}). Las llaves quedan en memoria: al reciclar el pool se cierran las sesiones. " +
                  "Configure DataProtection__RutaClaves con una carpeta donde el pool tenga permiso de Modificar.";
}

builder.Services.AddAntiforgery(o =>
{
    o.Cookie.HttpOnly = true;
    o.Cookie.SameSite = SameSiteMode.Strict;
    o.Cookie.SecurePolicy = permitirHttp ? CookieSecurePolicy.SameAsRequest : CookieSecurePolicy.Always;
});

// Cookie de TempData (mensajes entre pantallas): mismas reglas que las demás (informe NemesIIS de TI, 2026-12-09).
builder.Services.Configure<Microsoft.AspNetCore.Mvc.CookieTempDataProviderOptions>(o =>
{
    o.Cookie.HttpOnly = true;
    o.Cookie.SameSite = SameSiteMode.Lax;
    o.Cookie.SecurePolicy = permitirHttp ? CookieSecurePolicy.SameAsRequest : CookieSecurePolicy.Always;
});

// Límite de intentos de login por IP (además del bloqueo por usuario en SeguridadServicio).
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.AddPolicy(AppAccess.PoliticaLogin, ctx =>
        RateLimitPartition.GetFixedWindowLimiter(
            ctx.Connection.RemoteIpAddress?.ToString() ?? "sin-ip",
            _ => new FixedWindowRateLimiterOptions { PermitLimit = 20, Window = TimeSpan.FromMinutes(5), QueueLimit = 0 }));
    o.AddPolicy(AppAccess.PoliticaReto, ctx =>
        RateLimitPartition.GetFixedWindowLimiter(
            ctx.Connection.RemoteIpAddress?.ToString() ?? "sin-ip",
            _ => new FixedWindowRateLimiterOptions { PermitLimit = 60, Window = TimeSpan.FromMinutes(5), QueueLimit = 0 }));
    o.OnRejected = async (ctx, ct) =>
    {
        ctx.HttpContext.Response.ContentType = "text/plain; charset=utf-8";
        await ctx.HttpContext.Response.WriteAsync("Demasiados intentos. Espere unos minutos e intente de nuevo.", ct);
    };
});

var app = builder.Build();
if (avisoClaves != null)
    app.Logger.LogWarning("DataProtection: {Aviso}", avisoClaves);

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    app.UseHsts();
}

app.Use(async (ctx, next) =>
{
    ctx.Response.Headers["X-Content-Type-Options"] = "nosniff";
    ctx.Response.Headers["X-Frame-Options"] = "SAMEORIGIN";
    ctx.Response.Headers["Referrer-Policy"] = "strict-origin-when-cross-origin";
    await next();
});

app.UseHttpsRedirection();
app.UseStaticFiles();
// Navegación HTML: si un 400/404/413/500 llega sin cuerpo (antiforgery, tope de tamaño), mostrar página en español.
// AJAX/JSON y respuestas que ya traen cuerpo no se tocan.
app.UseStatusCodePagesWithReExecute("/Home/Codigo/{0}");
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

// Actividad para "Conectados ahora" (header del ADMIN).
app.Use(async (ctx, next) =>
{
    if (ctx.User.Identity?.IsAuthenticated == true)
        ctx.RequestServices.GetRequiredService<UsuariosConectados>().Registrar(ctx);
    await next();
});

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}");
app.MapHub<FaraMantenimiento.Hubs.TicketsHub>(FaraMantenimiento.Hubs.TicketsHub.Ruta);

app.Run();

public partial class Program
{
    public const string NombreCookie = ".Fara.Auth";
}
