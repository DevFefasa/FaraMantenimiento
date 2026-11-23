using System.Globalization;
using System.Text;
using FM.OrigenDatos.Modelos.Correo;
using FM.OrigenDatos.Modelos.Reportes;
using static FM.Programacion.Servicios.Correo.CorreoHtml;

namespace FM.Programacion.Servicios.Correo;

/// <summary>Correo ya armado: asunto, HTML y texto plano alternativo.</summary>
public sealed record CorreoRender(string Asunto, string Html, string Texto);

/// <summary>Eventos que generan correo (también se guardan como correopendiente.fcTipo).</summary>
public static class EventosCorreo
{
    public const string Bienvenida = "BIENVENIDA";
    public const string TicketCreado = "TICKET_CREADO";
    public const string TicketAsignado = "TICKET_ASIGNADO";
    public const string TicketAprobado = "TICKET_APROBADO";
    public const string TicketRechazado = "TICKET_RECHAZADO";
    public const string TicketEnEspera = "TICKET_EN_ESPERA";
    public const string TicketResuelto = "TICKET_RESUELTO";
    public const string TicketCerrado = "TICKET_CERRADO";
    public const string TicketNoConforme = "TICKET_NO_CONFORME";
    public const string TicketEjecucion = "TICKET_EJECUCION";
    public const string TicketReasignado = "TICKET_REASIGNADO";
    public const string TicketProgramado = "TICKET_PROGRAMADO";     // mig 133
    public const string TicketReprogramado = "TICKET_REPROGRAMADO"; // mig 133 (también cuando se quita la fecha)
    public const string PresupuestoEnviado = "PRESUPUESTO_ENVIADO";
    public const string PresupuestoAprobado = "PRESUPUESTO_APROBADO";
    public const string PresupuestoRechazado = "PRESUPUESTO_RECHAZADO";
    public const string SlaAlerta = "SLA_ALERTA";
    // Callers: ReporteMensualServicio. User: "reporte SLA del mes anterior"
    public const string ReporteMensual = "REPORTE_MENSUAL";
    // Callers: CorreoServicio.EncolarMaterialesComprasAsync. User: "lo envía por correo a la dirección de compras"
    public const string MaterialesCompras = "MATERIALES_COMPRAS";
}

/// <summary>Grupos de destinatarios que devuelve sp_correo_ticket_datos.</summary>
public static class GruposCorreo
{
    public const string Solicitante = "SOLICITANTE";
    public const string Responsable = "RESPONSABLE";
    public const string Jefatura = "JEFATURA";
    public const string Mantenimiento = "MANTENIMIENTO";
}

/// <summary>Plantillas HTML institucionales de FaraFix (todas en español).</summary>
public static class PlantillaCorreo
{
    private static readonly CultureInfo Cultura = CultureInfo.GetCultureInfo("es-HN");
    private const string Firma = "FaraFix · Departamento de Mantenimiento";

    private static string Fecha(DateTime? f) => f.HasValue ? f.Value.ToString("dd/MM/yyyy HH:mm", Cultura) : "—";

    public static string UrlTicket(string? urlBase, int fiTicketId) =>
        string.IsNullOrWhiteSpace(urlBase) ? "" : $"{urlBase.TrimEnd('/')}/Tickets/Detalle/{fiTicketId}";

    /// <summary>Página de confirmación de presupuesto por token (mig 140). Callers: CorreoServicio. User: no aprueba con GET.</summary>
    public static string UrlConfirmarPresupuesto(string? urlBase, string token) =>
        string.IsNullOrWhiteSpace(urlBase) || string.IsNullOrWhiteSpace(token)
            ? ""
            : $"{urlBase.TrimEnd('/')}/Tickets/ConfirmarPresupuesto?token={Uri.EscapeDataString(token)}";

    /// <summary>
    /// Correo de un evento de ticket para un destinatario.
    /// extra: comentario/motivo; tipoSla: POR_VENCER / VENCIDO_*.
    /// urlAprobar/urlRechazar: tokens de un solo uso (PRESUPUESTO_ENVIADO, mig 140).
    /// Callers: CorreoServicio. User: "lleva botones Aprobar y Rechazar con un enlace con token".
    /// </summary>
    public static CorreoRender Ticket(string evento, string grupo, string? nombreDestinatario, CorreoTicketModelo t,
        string? urlBase, string? extra = null, string? tipoSla = null, bool cierreAutomatico = false,
        string? urlAprobar = null, string? urlRechazar = null)
    {
        var url = UrlTicket(urlBase, t.FiId);
        var saludo = string.IsNullOrWhiteSpace(nombreDestinatario) ? "Hola," : $"Hola {nombreDestinatario.Trim()},";
        string etiqueta, tituloHtml, tituloTexto, intro, asunto, boton = "Ver ticket";
        var cajasExtra = new StringBuilder();
        var textoExtra = new StringBuilder();
        var botonesDecision = "";

        void Motivo(string etq, string? valor, bool rojo = true)
        {
            if (string.IsNullOrWhiteSpace(valor)) return;
            cajasExtra.Append(CajaTexto(etq, valor, rojo));
            textoExtra.AppendLine($"{etq}: {valor}");
        }

        switch (evento)
        {
            case EventosCorreo.TicketCreado when grupo == GruposCorreo.Solicitante:
                etiqueta = "Ticket recibido";
                tituloHtml = "Su solicitud fue " + Acento("registrada"); tituloTexto = "Su solicitud fue registrada";
                intro = "Recibimos su solicitud de mantenimiento. Le avisaremos por este medio cada vez que cambie de estado.";
                asunto = $"Ticket {t.FcNumero} registrado";
                break;
            case EventosCorreo.TicketCreado when grupo == GruposCorreo.Mantenimiento:
                etiqueta = "Emergencia";
                tituloHtml = "Nueva " + Acento("emergencia", rojo: true) + " por atender"; tituloTexto = "Nueva emergencia por atender";
                intro = "Se registró un ticket de emergencia. No requiere aprobación: asigne un responsable lo antes posible.";
                asunto = $"EMERGENCIA {t.FcNumero} · {t.FcSucursalNombre}";
                break;
            case EventosCorreo.TicketCreado:
                etiqueta = "Pendiente de aprobación";
                tituloHtml = "Nuevo ticket por " + Acento("aprobar"); tituloTexto = "Nuevo ticket por aprobar";
                intro = "Se registró un ticket de mantenimiento que requiere su evaluación y aprobación.";
                asunto = $"Ticket {t.FcNumero} pendiente de aprobación";
                break;
            case EventosCorreo.TicketAsignado when grupo == GruposCorreo.Responsable:
                etiqueta = "Ticket asignado";
                tituloHtml = "Se le asignó un " + Acento("ticket"); tituloTexto = "Se le asignó un ticket";
                intro = "Usted es el responsable de atender este ticket de mantenimiento.";
                asunto = $"Ticket {t.FcNumero} asignado a usted";
                if (t.FdFechaProgramada.HasValue) Motivo("Fecha programada", Fecha(t.FdFechaProgramada), rojo: false);
                break;
            case EventosCorreo.TicketAsignado:
                etiqueta = "Ticket asignado";
                tituloHtml = "Su ticket fue " + Acento("asignado"); tituloTexto = "Su ticket fue asignado";
                intro = "Su solicitud ya tiene un responsable asignado.";
                asunto = $"Ticket {t.FcNumero} asignado";
                Motivo("Responsable", t.FcResponsableNombre, rojo: false);
                if (t.FdFechaProgramada.HasValue) Motivo("Fecha programada", Fecha(t.FdFechaProgramada), rojo: false);
                break;
            case EventosCorreo.TicketAprobado:
                etiqueta = "Ticket aprobado";
                tituloHtml = "Su ticket fue " + Acento("aprobado"); tituloTexto = "Su ticket fue aprobado";
                intro = "Su solicitud fue aprobada y pasa al equipo de mantenimiento para su asignación.";
                asunto = $"Ticket {t.FcNumero} aprobado";
                Motivo("Comentario", extra, rojo: false);
                break;
            case EventosCorreo.TicketRechazado:
                etiqueta = "Ticket rechazado";
                tituloHtml = "Su ticket fue " + Acento("rechazado", rojo: true); tituloTexto = "Su ticket fue rechazado";
                intro = "Su solicitud no fue aprobada. Revise el motivo a continuación.";
                asunto = $"Ticket {t.FcNumero} rechazado";
                // Mig 133: motivo del catálogo + comentario de quien rechazó.
                cajasExtra.Append(CajaTexto("Motivo del rechazo", string.IsNullOrWhiteSpace(t.FcMotivoRechazoNombre) ? extra : t.FcMotivoRechazoNombre));
                textoExtra.AppendLine($"Motivo del rechazo: {(string.IsNullOrWhiteSpace(t.FcMotivoRechazoNombre) ? (string.IsNullOrWhiteSpace(extra) ? "Sin detalle adicional." : extra) : t.FcMotivoRechazoNombre)}");
                if (!string.IsNullOrWhiteSpace(t.FcMotivoRechazoNombre)) Motivo("Comentario", extra);
                break;
            case EventosCorreo.TicketProgramado:
                etiqueta = "Trabajo programado";
                tituloHtml = "El trabajo fue " + Acento("programado"); tituloTexto = "El trabajo fue programado";
                intro = grupo == GruposCorreo.Solicitante
                    ? "Ya hay fecha para atender su solicitud de mantenimiento."
                    : "Se definió la fecha para atender este ticket.";
                asunto = $"Ticket {t.FcNumero}: programado para el {Fecha(t.FdFechaProgramada)}";
                Motivo("Fecha programada", Fecha(t.FdFechaProgramada), rojo: false);
                Motivo("Responsable", t.FcResponsableNombre, rojo: false);
                break;
            case EventosCorreo.TicketReprogramado:
                etiqueta = "Trabajo reprogramado";
                tituloHtml = "El trabajo fue " + Acento("reprogramado"); tituloTexto = "El trabajo fue reprogramado";
                intro = t.FdFechaProgramada.HasValue
                    ? "Cambió la fecha en que se atenderá el trabajo."
                    : "Se quitó la fecha programada; le avisaremos cuando haya una nueva.";
                asunto = t.FdFechaProgramada.HasValue
                    ? $"Ticket {t.FcNumero}: reprogramado para el {Fecha(t.FdFechaProgramada)}"
                    : $"Ticket {t.FcNumero}: sin fecha programada";
                Motivo("Nueva fecha", t.FdFechaProgramada.HasValue ? Fecha(t.FdFechaProgramada) : "Por definir", rojo: false);
                Motivo("Fecha anterior", extra, rojo: false);
                Motivo("Responsable", t.FcResponsableNombre, rojo: false);
                break;
            case EventosCorreo.TicketEnEspera:
                etiqueta = "Ticket en espera";
                tituloHtml = "Su ticket está " + Acento("en espera"); tituloTexto = "Su ticket está en espera";
                intro = "El trabajo se pausó temporalmente. El tiempo en espera no cuenta para el SLA.";
                asunto = $"Ticket {t.FcNumero} en espera";
                Motivo("Motivo de espera", t.FcMotivoEsperaNombre);
                Motivo("Comentario", extra);
                break;
            case EventosCorreo.TicketResuelto:
                etiqueta = "Ticket resuelto";
                tituloHtml = "Su ticket fue " + Acento("resuelto"); tituloTexto = "Su ticket fue resuelto";
                intro = "El equipo de mantenimiento marcó el trabajo como terminado. Ingrese para validarlo y responder la encuesta de satisfacción; si no lo valida, el ticket se cerrará automáticamente.";
                asunto = $"Ticket {t.FcNumero} resuelto: valide el trabajo";
                boton = "Validar y calificar";
                Motivo("Comentario", extra, rojo: false);
                break;
            case EventosCorreo.TicketCerrado:
                etiqueta = "Ticket cerrado";
                tituloHtml = "Su ticket fue " + Acento("cerrado"); tituloTexto = "Su ticket fue cerrado";
                intro = cierreAutomatico
                    ? "El ticket se cerró automáticamente porque no se validó dentro del plazo."
                    : "El ticket quedó cerrado. Gracias por usar FaraFix.";
                asunto = $"Ticket {t.FcNumero} cerrado";
                Motivo("Comentario", cierreAutomatico ? null : extra, rojo: false);
                break;
            case EventosCorreo.TicketNoConforme:
                etiqueta = "No conforme";
                tituloHtml = "El solicitante reporta el trabajo " + Acento("no conforme", rojo: true); tituloTexto = "Trabajo no conforme";
                intro = "El solicitante revisó el trabajo y no quedó conforme. El ticket volvió a En proceso para que se revise de nuevo.";
                asunto = $"Ticket {t.FcNumero} no conforme: revisar de nuevo";
                Motivo("Lo que sigue fallando", extra);
                break;
            case EventosCorreo.TicketEjecucion:
                etiqueta = "Avance del trabajo";
                tituloHtml = "Se registró el " + Acento("trabajo realizado"); tituloTexto = "Se registró el trabajo realizado";
                intro = "El equipo de mantenimiento registró la ejecución del trabajo en su ticket.";
                asunto = $"Ticket {t.FcNumero}: trabajo registrado";
                Motivo("Responsable", t.FcResponsableNombre, rojo: false);
                Motivo("Trabajo realizado", extra, rojo: false);
                break;
            case EventosCorreo.TicketReasignado:
                etiqueta = "Ticket reasignado";
                tituloHtml = "Ya no es responsable de este " + Acento("ticket"); tituloTexto = "Ya no es responsable de este ticket";
                intro = "El ticket se asignó a otro responsable. Ya no necesita atenderlo.";
                asunto = $"Ticket {t.FcNumero} reasignado";
                Motivo("Nuevo responsable", t.FcResponsableNombre, rojo: false);
                break;
            case EventosCorreo.PresupuestoEnviado:
                etiqueta = "Presupuesto por aprobar";
                tituloHtml = "Presupuesto de proveedor por " + Acento("aprobar"); tituloTexto = "Presupuesto de proveedor por aprobar";
                intro = "Mantenimiento registró el presupuesto del proveedor externo. Revise la cotización y apruébelo o rechácelo; el trabajo no puede iniciar sin su aprobación. Los botones abren una página de confirmación (no deciden al hacer clic en el correo).";
                asunto = $"Ticket {t.FcNumero}: presupuesto por aprobar";
                boton = "Ver ticket";
                Motivo("Proveedor", t.FcResponsableNombre, rojo: false);
                Motivo("Presupuesto", extra, rojo: false);
                // Mig 140: botones Aprobar/Rechazar con token de un solo uso.
                if (!string.IsNullOrWhiteSpace(urlAprobar) || !string.IsNullOrWhiteSpace(urlRechazar))
                {
                    botonesDecision = BotonesAprobarRechazar(urlAprobar, urlRechazar);
                    if (!string.IsNullOrWhiteSpace(urlAprobar)) textoExtra.AppendLine($"Aprobar: {urlAprobar}");
                    if (!string.IsNullOrWhiteSpace(urlRechazar)) textoExtra.AppendLine($"Rechazar: {urlRechazar}");
                }
                break;
            case EventosCorreo.PresupuestoAprobado:
                etiqueta = "Presupuesto aprobado";
                tituloHtml = "El presupuesto fue " + Acento("aprobado"); tituloTexto = "El presupuesto fue aprobado";
                intro = "Jefatura aprobó el presupuesto del proveedor. Ya se puede iniciar el trabajo.";
                asunto = $"Ticket {t.FcNumero}: presupuesto aprobado";
                Motivo("Proveedor", t.FcResponsableNombre, rojo: false);
                Motivo("Presupuesto", extra, rojo: false);
                break;
            case EventosCorreo.PresupuestoRechazado:
                etiqueta = "Presupuesto rechazado";
                tituloHtml = "El presupuesto fue " + Acento("rechazado", rojo: true); tituloTexto = "El presupuesto fue rechazado";
                intro = "Jefatura rechazó el presupuesto del proveedor. Revise el motivo y registre otro presupuesto.";
                asunto = $"Ticket {t.FcNumero}: presupuesto rechazado";
                Motivo("Proveedor", t.FcResponsableNombre, rojo: false);
                Motivo("Presupuesto y motivo", extra);
                break;
            case EventosCorreo.SlaAlerta:
                var vencido = (tipoSla ?? "").StartsWith("VENCIDO", StringComparison.OrdinalIgnoreCase);
                var que = (tipoSla ?? "").ToUpperInvariant() switch
                {
                    "VENCIDO_RESPUESTA" => "respuesta",
                    "VENCIDO_SOLUCION" => "solución",
                    _ => ""
                };
                etiqueta = "Alerta SLA";
                tituloHtml = vencido
                    ? "SLA de " + Codificar(que) + " " + Acento("vencido", rojo: true)
                    : "SLA " + Acento("por vencer", rojo: true);
                tituloTexto = vencido ? $"SLA de {que} vencido" : "SLA por vencer";
                intro = vencido
                    ? "Este ticket superó el tiempo acordado. Dele prioridad y actualice su estado."
                    : "Este ticket está cerca de su tiempo límite. Atiéndalo para cumplir el SLA.";
                asunto = vencido ? $"SLA vencido · Ticket {t.FcNumero}" : $"SLA por vencer · Ticket {t.FcNumero}";
                cajasExtra.Append(FilaCajas(CajaDato("Límite respuesta", Fecha(t.FdLimiteRespuesta), true), CajaDato("Límite solución", Fecha(t.FdLimiteSolucion), true)));
                textoExtra.AppendLine($"Límite respuesta: {Fecha(t.FdLimiteRespuesta)}");
                textoExtra.AppendLine($"Límite solución: {Fecha(t.FdLimiteSolucion)}");
                Motivo("Responsable", t.FcResponsableNombre, rojo: false);
                Motivo("Detalle", extra);
                break;
            default:
                etiqueta = "Actualización de ticket";
                tituloHtml = "Actualización del " + Acento("ticket"); tituloTexto = "Actualización del ticket";
                intro = "Hubo un cambio en el ticket.";
                asunto = $"Ticket {t.FcNumero} actualizado";
                break;
        }

        var contenido = new StringBuilder()
            .Append(Parrafo(Codificar(saludo)))
            .Append(Parrafo(Codificar(intro)))
            .Append(FilaCajas(CajaDato("Ticket", t.FcNumero), CajaDato("Estado", t.FcEstadoNombre)))
            .Append(FilaCajas(CajaDato("Sucursal", t.FcSucursalNombre), CajaDato("Prioridad", t.FcPrioridadNombre)))
            .Append(cajasExtra)
            .Append(CajaTexto("Descripción", t.FcDescripcion, rojo: false))
            .Append(botonesDecision)
            .Append(Boton(boton, url))
            .Append(EnlaceAlterno(url))
            .ToString();
        var html = PlantillaBase(asunto, $"{tituloTexto} · {t.FcNumero}", etiqueta, tituloHtml, contenido, Firma);

        var texto = new StringBuilder()
            .AppendLine("FARA MANTENIMIENTO · FEFASA").AppendLine()
            .AppendLine(tituloTexto.ToUpperInvariant()).AppendLine()
            .AppendLine(saludo).AppendLine(intro).AppendLine()
            .AppendLine($"Ticket: {t.FcNumero}")
            .AppendLine($"Estado: {t.FcEstadoNombre}")
            .AppendLine($"Sucursal: {t.FcSucursalNombre}")
            .AppendLine($"Prioridad: {t.FcPrioridadNombre}")
            .Append(textoExtra)
            .AppendLine($"Descripción: {t.FcDescripcion}");
        if (!string.IsNullOrWhiteSpace(url)) texto.AppendLine().AppendLine($"{boton}: {url}");
        texto.AppendLine().AppendLine("Mensaje automático; no responda a este correo.");

        return new CorreoRender(asunto, html, texto.ToString());
    }

    /// <summary>
    /// Correo a Compras con Excel de materiales (mig 141).
    /// Callers: CorreoServicio.EncolarMaterialesComprasAsync. User: "lo envía por correo a la dirección de compras".
    /// </summary>
    public static CorreoRender MaterialesCompras(CorreoTicketModelo t, string? urlBase, int cantidadMateriales)
    {
        var url = UrlTicket(urlBase, t.FiId);
        var asunto = $"Ticket {t.FcNumero}: lista de materiales para compras";
        var intro = $"Mantenimiento envió la lista de materiales del ticket {t.FcNumero} ({cantidadMateriales} ítem(s)). Se adjunta el Excel borrador (código SAP, descripción, cantidad, unidad, bodega). Cuando genere la orden, súbala en el ticket (etapa Compra).";
        var contenido = new StringBuilder()
            .Append(Parrafo("Hola,"))
            .Append(Parrafo(Codificar(intro)))
            .Append(FilaCajas(CajaDato("Ticket", t.FcNumero), CajaDato("Sucursal", t.FcSucursalNombre)))
            .Append(CajaTexto("Excel adjunto", "Borrador de materiales para preparar la orden de compra/venta.", rojo: false))
            .Append(Boton("Ver ticket", url))
            .Append(EnlaceAlterno(url))
            .ToString();
        var html = PlantillaBase(asunto, $"Materiales · {t.FcNumero}", "Compras", "Lista de " + Acento("materiales"), contenido, Firma);
        var texto = new StringBuilder()
            .AppendLine("FARA MANTENIMIENTO · FEFASA").AppendLine()
            .AppendLine(asunto).AppendLine().AppendLine(intro).AppendLine()
            .AppendLine($"Ticket: {t.FcNumero}").AppendLine($"Sucursal: {t.FcSucursalNombre}");
        if (!string.IsNullOrWhiteSpace(url)) texto.AppendLine().AppendLine($"Ver ticket: {url}");
        return new CorreoRender(asunto, html, texto.ToString());
    }

    /// <summary>
    /// Reporte mensual SLA (mig 135): resumen HTML; el Excel va como adjunto aparte.
    /// Callers: ReporteMensualServicio. User: "cumplimiento por prioridad y categoria... abiertos... vencidos"
    /// </summary>
    public static CorreoRender ReporteMensual(
        string periodoEtiqueta,
        DateTime desde, DateTime hasta,
        IReadOnlyList<ReporteSlaModelo> slaPrioridad,
        IReadOnlyList<ReporteSlaCategoriaModelo> slaCategoria,
        IReadOnlyList<ReporteTiempoCerradoModelo> tiemposCerrados,
        IReadOnlyList<ReporteAbiertoAntiguoModelo> abiertos,
        IReadOnlyList<ReporteVencidoModelo> vencidos,
        int totalTicketsMes,
        string? urlBase)
    {
        var asunto = $"Reporte mensual SLA · {periodoEtiqueta}";
        var urlReportes = string.IsNullOrWhiteSpace(urlBase) ? "" : $"{urlBase.TrimEnd('/')}/Reportes";
        var sb = new StringBuilder();
        sb.Append(Parrafo(Codificar($"Resumen de mantenimiento del periodo {periodoEtiqueta} ({desde:dd/MM/yyyy} – {hasta:dd/MM/yyyy}).")));
        sb.Append(FilaCajas(CajaDato("Tickets del mes", totalTicketsMes.ToString(Cultura)), CajaDato("Vencidos abiertos", vencidos.Count.ToString(Cultura), true)));

        sb.Append(Parrafo("<strong>Cumplimiento SLA por prioridad</strong>"));
        if (slaPrioridad.Count == 0) sb.Append(Parrafo(Codificar("Sin datos."), secundario: true));
        foreach (var x in slaPrioridad.Take(12))
            sb.Append(CajaDato($"{x.FcPrioridadNombre} ({x.FiTickets})",
                $"Resp. {Pct(x.FnPctSlaRespuesta)} · Sol. {Pct(x.FnPctSlaSolucion)}"));

        sb.Append(Parrafo("<strong>Cumplimiento SLA por categoría</strong>"));
        if (slaCategoria.Count == 0) sb.Append(Parrafo(Codificar("Sin datos."), secundario: true));
        foreach (var x in slaCategoria.Take(12))
            sb.Append(CajaDato($"{x.FcCategoriaNombre} ({x.FiTickets})",
                $"Resp. {Pct(x.FnPctSlaRespuesta)} · Sol. {Pct(x.FnPctSlaSolucion)}"));

        sb.Append(Parrafo("<strong>Tickets cerrados · tiempos (h) min / prom / máx</strong>"));
        if (tiemposCerrados.Count == 0) sb.Append(Parrafo(Codificar("Sin cierres en el periodo."), secundario: true));
        foreach (var x in tiemposCerrados.Take(12))
            sb.Append(CajaDato($"{x.FcPrioridadNombre} ({x.FiTickets})",
                $"{Horas(x.FnHorasMin)} / {Horas(x.FnHorasPromedio)} / {Horas(x.FnHorasMax)}"));

        sb.Append(Parrafo("<strong>Abiertos más antiguos</strong>"));
        if (abiertos.Count == 0) sb.Append(Parrafo(Codificar("Ninguno."), secundario: true));
        foreach (var x in abiertos.Take(10))
            sb.Append(CajaDato($"{x.FcNumero} · {x.FiDiasAbierto} días",
                $"{x.FcSucursalNombre} · {x.FcEstadoNombre} · {x.FcPrioridadNombre}"));

        sb.Append(Parrafo("<strong>Vencidos (abiertos)</strong>"));
        if (vencidos.Count == 0) sb.Append(Parrafo(Codificar("Ninguno."), secundario: true));
        foreach (var x in vencidos.Take(10))
            sb.Append(CajaDato($"{x.FcNumero} · {x.FcTipoVencimiento}",
                $"{x.FcSucursalNombre} · Lím. sol. {Fecha(x.FdLimiteSolucion)}", etiquetaRoja: true));

        sb.Append(CajaTexto("Excel adjunto", "Se adjunta el detalle de todos los tickets del mes con fechas por etapa.", rojo: false));
        sb.Append(Boton("Ver reportes", urlReportes)).Append(EnlaceAlterno(urlReportes));

        var html = PlantillaBase(asunto, $"Reporte SLA {periodoEtiqueta}", "Reporte mensual",
            "Reporte " + Acento("mensual") + " de SLA", sb.ToString(), Firma);

        var texto = new StringBuilder()
            .AppendLine("FARA MANTENIMIENTO · FEFASA").AppendLine()
            .AppendLine($"REPORTE MENSUAL SLA · {periodoEtiqueta}").AppendLine()
            .AppendLine($"Del {desde:dd/MM/yyyy} al {hasta:dd/MM/yyyy}")
            .AppendLine($"Tickets del mes: {totalTicketsMes}")
            .AppendLine($"Vencidos abiertos: {vencidos.Count}")
            .AppendLine().AppendLine("Detalle completo en el Excel adjunto.")
            .AppendLine().AppendLine("Mensaje automático; no responda a este correo.");
        return new CorreoRender(asunto, html, texto.ToString());

        static string Pct(decimal? n) => n.HasValue ? n.Value.ToString("0.#", Cultura) + "%" : "—";
        static string Horas(decimal? n) => n.HasValue ? n.Value.ToString("0.##", Cultura) : "—";
    }

    /// <summary>
    /// Bienvenida: el cuerpo lo encola Seguridad en texto plano (cifrado). Las líneas "Etiqueta: valor"
    /// se muestran como cajas de datos y el resto como párrafos.
    /// </summary>
    public static CorreoRender DesdeTexto(string asunto, string cuerpoPlano, string? urlBase, bool esBienvenida)
    {
        var contenido = new StringBuilder();
        foreach (var lineaCruda in cuerpoPlano.Replace("\r", "").Split('\n'))
        {
            var linea = lineaCruda.Trim();
            if (linea.Length == 0) continue;
            var i = linea.IndexOf(':');
            // "Etiqueta: valor" con etiqueta corta (hasta 3 palabras) y valor no vacío.
            var esDato = i > 0 && i < 40 && i < linea.Length - 1
                         && linea[..i].Split(' ', StringSplitOptions.RemoveEmptyEntries).Length <= 3;
            if (esDato)
                contenido.Append(CajaDato(linea[..i].Trim(), linea[(i + 1)..].Trim()));
            else
                contenido.Append(Parrafo(Codificar(linea)));
        }
        var url = string.IsNullOrWhiteSpace(urlBase) ? "" : $"{urlBase.TrimEnd('/')}/Account/Login";
        contenido.Append(Boton("Ingresar a FaraFix", url)).Append(EnlaceAlterno(url));
        if (esBienvenida)
            contenido.Append(CajaSeguridad("La contraseña es temporal: el sistema le pedirá crear una clave personal al ingresar. No la comparta con nadie."));

        var titulo = esBienvenida ? "Bienvenido a " + Acento("FaraFix") : Codificar(asunto);
        var html = PlantillaBase(asunto, asunto, esBienvenida ? "Bienvenida" : "Aviso", titulo, contenido.ToString(), Firma);
        var texto = "FARA MANTENIMIENTO · FEFASA\n\n" + cuerpoPlano.Trim()
                    + (string.IsNullOrWhiteSpace(url) ? "" : $"\n\nIngresar: {url}")
                    + "\n\nMensaje automático; no responda a este correo.";
        return new CorreoRender(asunto, html, texto);
    }
}
