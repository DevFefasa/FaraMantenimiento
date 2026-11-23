// Callers: SlaTarea (día 1); ReportesController.EnviarMensual
// API: IntentarEnvioAutomaticoAsync, EnviarAhoraAsync
// Schema: parametro REPORTE_MENSUAL_DESTINATARIOS / ULTIMO_PERIODO; sp_reporte_mensual_*
// User: "El dia 1 de cada mes se envia automaticamente un correo con el reporte SLA del mes anterior... Excel adjunto... boton Enviar ahora"

using System.Globalization;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Repositorios;
using FM.Programacion.Servicios.Correo;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace FM.Programacion.Servicios;

public class ReporteMensualServicio
{
    public const string ClaveDestinatarios = "REPORTE_MENSUAL_DESTINATARIOS";
    public const string ClaveUltimoPeriodo = "REPORTE_MENSUAL_ULTIMO_PERIODO";

    private static readonly CultureInfo Cultura = CultureInfo.GetCultureInfo("es-HN");
    private static readonly string MimeExcel = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    private readonly ReporteRepositorio _reportes;
    private readonly CatalogoRepositorio _catalogos;
    private readonly CorreoServicio _correos;
    private readonly ExportacionServicio _exportacion;
    private readonly SmtpOptions _smtp;
    private readonly ILogger<ReporteMensualServicio> _log;

    public ReporteMensualServicio(
        ReporteRepositorio reportes,
        CatalogoRepositorio catalogos,
        CorreoServicio correos,
        ExportacionServicio exportacion,
        IOptions<SmtpOptions> smtp,
        ILogger<ReporteMensualServicio> log)
    {
        _reportes = reportes;
        _catalogos = catalogos;
        _correos = correos;
        _exportacion = exportacion;
        _smtp = smtp.Value;
        _log = log;
    }

    /// <summary>Mes calendario anterior a la fecha de referencia (día 1 → envía el mes pasado).</summary>
    public static (DateTime Desde, DateTime Hasta, string PeriodoYyyyMm, string Etiqueta) PeriodoMesAnterior(DateTime? referencia = null)
    {
        var hoy = (referencia ?? DateTime.Today).Date;
        var primerEsteMes = new DateTime(hoy.Year, hoy.Month, 1);
        var desde = primerEsteMes.AddMonths(-1);
        var hasta = primerEsteMes.AddDays(-1);
        var periodo = desde.ToString("yyyy-MM", CultureInfo.InvariantCulture);
        var etiqueta = desde.ToString("MMMM yyyy", Cultura);
        if (!string.IsNullOrEmpty(etiqueta))
            etiqueta = char.ToUpper(etiqueta[0], Cultura) + etiqueta[1..];
        return (desde, hasta, periodo, etiqueta);
    }

    /// <summary>Automático desde SlaTarea: solo día 1, si hay destinatarios y el periodo aún no se envió.</summary>
    public async Task<RespuestaSp> IntentarEnvioAutomaticoAsync(DateTime? ahora = null, CancellationToken ct = default)
    {
        var refFecha = ahora ?? DateTime.Now;
        if (refFecha.Day != 1)
            return new RespuestaSp { FiCodigo = 200, FcMensaje = "No es día 1; se omite el reporte mensual", FbSucces = true };

        var (_, _, periodo, _) = PeriodoMesAnterior(refFecha);
        var ultimo = await LeerParametroAsync(ClaveUltimoPeriodo, ct);
        if (string.Equals(ultimo?.Trim(), periodo, StringComparison.OrdinalIgnoreCase))
            return new RespuestaSp { FiCodigo = 200, FcMensaje = $"El reporte de {periodo} ya fue enviado", FbSucces = true };

        var dest = await LeerParametroAsync(ClaveDestinatarios, ct);
        if (CorreoLista.ExtraerValidos(dest).Count == 0)
        {
            _log.LogInformation("Reporte mensual {Periodo}: sin destinatarios en {Clave}; se omite.", periodo, ClaveDestinatarios);
            return new RespuestaSp { FiCodigo = 200, FcMensaje = "Sin destinatarios configurados; no se envía", FbSucces = true };
        }

        return await EnviarInternoAsync(refFecha, forzar: false, marcarEnviado: true, ct);
    }

    /// <summary>Botón «Enviar ahora» en Reportes: fuerza el envío del mes anterior (exige destinatarios).</summary>
    public Task<RespuestaSp> EnviarAhoraAsync(CancellationToken ct = default) =>
        EnviarInternoAsync(DateTime.Now, forzar: true, marcarEnviado: true, ct);

    private async Task<RespuestaSp> EnviarInternoAsync(DateTime referencia, bool forzar, bool marcarEnviado, CancellationToken ct)
    {
        try
        {
            var (desde, hasta, periodo, etiqueta) = PeriodoMesAnterior(referencia);

            var destRaw = await LeerParametroAsync(ClaveDestinatarios, ct);
            var destinatarios = CorreoLista.ExtraerValidos(destRaw);
            if (destinatarios.Count == 0)
                return new RespuestaSp
                {
                    FiCodigo = 400,
                    FcMensaje = $"Configure correos en el parámetro {ClaveDestinatarios} (separados por coma)",
                    FbSucces = false
                };

            if (!forzar)
            {
                var ultimo = await LeerParametroAsync(ClaveUltimoPeriodo, ct);
                if (string.Equals(ultimo?.Trim(), periodo, StringComparison.OrdinalIgnoreCase))
                    return new RespuestaSp { FiCodigo = 200, FcMensaje = $"El reporte de {periodo} ya fue enviado", FbSucces = true };
            }

            var ind = await _reportes.MensualIndicadoresAsync(desde, hasta, ct);
            if (!ind.Cabecera.FbSucces)
                return ind.Cabecera;

            var det = await _reportes.MensualDetalleAsync(desde, hasta, ct);
            if (!det.Cabecera.FbSucces)
                return det.Cabecera;

            var excel = _exportacion.ExcelReporteMensual(etiqueta, det.Tickets);
            var adjunto = new CorreoAdjunto($"reporte_mensual_{periodo}.xlsx", MimeExcel, excel);

            var correo = PlantillaCorreo.ReporteMensual(
                etiqueta, desde, hasta,
                ind.SlaPrioridad, ind.SlaCategoria, ind.TiemposCerrados,
                det.Abiertos, det.Vencidos, det.Tickets.Count, _smtp.UrlBase);

            var encolados = 0;
            foreach (var para in destinatarios)
            {
                if (await _correos.EncolarAsync(para, correo, EventosCorreo.ReporteMensual, null, null, new[] { adjunto }, ct))
                    encolados++;
            }

            if (encolados == 0)
                return new RespuestaSp { FiCodigo = 500, FcMensaje = "No se pudo encolar el correo a ningún destinatario", FbSucces = false };

            if (marcarEnviado)
            {
                var marca = await _reportes.MensualMarcarEnviadoAsync(periodo, ct);
                if (!marca.FbSucces)
                    _log.LogWarning("Reporte mensual encolado pero no se marcó el periodo {Periodo}: {Mensaje}", periodo, marca.FcMensaje);
            }

            _log.LogInformation("Reporte mensual {Periodo} encolado a {N} destinatario(s).", periodo, encolados);
            return new RespuestaSp
            {
                FiCodigo = 200,
                FcMensaje = $"Reporte de {etiqueta} encolado a {encolados} destinatario(s)",
                FbSucces = true,
                FjData = $"{{\"periodo\":\"{periodo}\",\"encolados\":{encolados},\"tickets\":{det.Tickets.Count}}}"
            };
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            _log.LogError(ex, "Error al generar/enviar el reporte mensual");
            return new RespuestaSp { FiCodigo = 500, FcMensaje = "Ocurrió un error al enviar el reporte mensual", FbSucces = false };
        }
    }

    private async Task<string?> LeerParametroAsync(string clave, CancellationToken ct)
    {
        var lista = await _catalogos.ParametroListarAsync(soloActivos: true, ct);
        if (!lista.FbSucces) return null;
        return lista.Datos.FirstOrDefault(p => string.Equals(p.FcClave, clave, StringComparison.OrdinalIgnoreCase))?.FcValor;
    }
}
