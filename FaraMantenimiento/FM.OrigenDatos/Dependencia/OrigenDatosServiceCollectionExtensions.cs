using FM.OrigenDatos.Api;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Repositorios;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace FM.OrigenDatos.Dependencia;

public static class OrigenDatosServiceCollectionExtensions
{
    public static IServiceCollection AddOrigenDatos(this IServiceCollection services, IConfiguration config)
    {
        services.Configure<ActiveDirectoryOptions>(config.GetSection(ActiveDirectoryOptions.Section));
        services.AddHttpClient("ActiveDirectory", (sp, client) =>
        {
            var opt = config.GetSection(ActiveDirectoryOptions.Section).Get<ActiveDirectoryOptions>()
                      ?? new ActiveDirectoryOptions();
            if (!string.IsNullOrWhiteSpace(opt.BaseUrl))
                client.BaseAddress = new Uri(opt.BaseUrl.TrimEnd('/') + "/");
            client.Timeout = TimeSpan.FromSeconds(20);
        });

        // Hub de usuarios del Portal FEFASA (sesión compartida, cookie fefasa_sso). Sin BaseUrl queda deshabilitado.
        services.Configure<UsuariosHubOptions>(config.GetSection(UsuariosHubOptions.Section));
        services.AddHttpClient("UsuariosApi", (sp, client) =>
        {
            var url = config[$"{UsuariosHubOptions.Section}:BaseUrl"];
            if (!string.IsNullOrWhiteSpace(url))
                client.BaseAddress = new Uri(url.TrimEnd('/') + "/");
            client.Timeout = TimeSpan.FromSeconds(3); // el login directo espera al hub: corto para no frenarlo
        });
        services.AddScoped<IUsuariosHubApi, UsuariosHubApi>();

        services.AddSingleton<IFabricaConexion, FabricaConexion>();
        services.AddScoped<IEjecutorSp, EjecutorSp>();
        services.AddScoped<IActiveDirectoryApi, ActiveDirectoryApi>();
        services.AddScoped<SeguridadRepositorio>();
        services.AddScoped<WebAuthnRepositorio>();
        services.AddScoped<CorreoPendienteRepositorio>();
        services.AddScoped<CorreoRepositorio>();
        services.AddScoped<AdjuntoRepositorio>();
        services.AddScoped<CatalogoRepositorio>();
        services.AddScoped<TicketRepositorio>();
        services.AddScoped<ReporteRepositorio>();
        services.AddScoped<PreventivoRepositorio>();
        services.AddScoped<MontacargasRepositorio>();
        // Callers: SapServicio (Programacion). API: DI SapHanaRepositorio. Schema: ConnectionStrings:SapHana, Sap:Esquema.
        // Confirm: no AddScoped SapHana previo. User: "Copia el patrón... FM.OrigenDatos repositorio SAP, FM.Programacion servicio"
        services.AddScoped<SapHanaRepositorio>();
        return services;
    }
}
