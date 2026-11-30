using Fido2NetLib;
using FM.OrigenDatos.Dependencia;
using FM.Programacion.Opciones;
using FM.Programacion.Servicios;
using FM.Programacion.Servicios.Correo;
using FM.Programacion.Tareas;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace FM.Programacion.Dependencia;

public static class ProgramacionServiceCollectionExtensions
{
    public static IServiceCollection AddProgramacion(this IServiceCollection services, IConfiguration config)
    {
        services.AddOrigenDatos(config);
        services.Configure<AdjuntosOptions>(config.GetSection(AdjuntosOptions.Section));

        services.AddScoped<SeguridadServicio>();
        services.Configure<WebAuthnOptions>(config.GetSection(WebAuthnOptions.Seccion));
        services.AddSingleton<IFido2>(sp =>
        {
            var o = sp.GetRequiredService<IOptions<WebAuthnOptions>>().Value;
            return new Fido2(new Fido2Configuration
            {
                ServerDomain = o.ServerDomain,
                ServerName = o.ServerName,
                Origins = o.Origins.Where(x => !string.IsNullOrWhiteSpace(x)).ToHashSet(StringComparer.OrdinalIgnoreCase)
            });
        });
        services.AddScoped<WebAuthnServicio>();
        services.AddScoped<CorreoPendienteServicio>();
        services.Configure<SmtpOptions>(config.GetSection(SmtpOptions.Seccion));
        services.AddScoped<ISmtpCorreoSender, SmtpCorreoSender>();
        services.AddScoped<CorreoServicio>();
        services.AddScoped<AdjuntoServicio>();
        services.AddScoped<CatalogoServicio>();
        services.AddScoped<TicketServicio>();
        services.AddScoped<SlaServicio>();
        // Callers: SlaTarea / ReportesController. User: "reporte mensual por correo"
        services.AddScoped<ReporteServicio>();
        services.AddScoped<ReporteMensualServicio>();
        services.AddScoped<TiempoServicio>();
        services.AddScoped<ExportacionServicio>();
        services.AddScoped<PreventivoServicio>();
        services.AddScoped<MontacargasServicio>();
        // Callers: TicketsController. API: DI SapServicio. Schema: N/A (usa SapHanaRepositorio).
        // Confirm: SapHanaRepositorio registrado en OrigenDatos. User: "FM.Programacion servicio"
        services.AddScoped<SapServicio>();
        services.AddHostedService<PreventivoTarea>();
        services.AddHostedService<SlaTarea>();
        services.AddHostedService<CorreoTarea>();
        return services;
    }
}
