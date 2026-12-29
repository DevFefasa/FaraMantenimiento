using System.Security.Claims;
using FaraMantenimiento.Helpers;
using FaraMantenimiento.ViewModels.Tickets;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Adjunto;
using FM.OrigenDatos.Modelos.Tickets;
using FM.Programacion.Constantes;
using FM.Programacion.Servicios;
using FM.Programacion.Servicios.Tickets;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.Controllers;

[Authorize]
public class TicketsController : Controller
{
    private readonly TicketServicio _tickets;
    private readonly CatalogoServicio _catalogos;
    private readonly ExportacionServicio _exportacion;
    private readonly SapServicio _sap;

    // Callers: Program.cs DI. API: BuscarArticulosSap/BuscarProveedoresSap. Schema: ConnectionStrings:SapHana, Sap:Esquema.
    // Confirm: SapServicio registrado en ProgramacionServiceCollectionExtensions.
    // User instruction: "Endpoints de búsqueda (AJAX, mínimo 2 letras, máximo 30 resultados) para artículos... y proveedores"
    public TicketsController(TicketServicio tickets, CatalogoServicio catalogos, ExportacionServicio exportacion, SapServicio sap)
    {
        _tickets = tickets;
        _catalogos = catalogos;
        _exportacion = exportacion;
        _sap = sap;
    }

    private int UsuarioId => AppAccess.UsuarioId(User) ?? 0;
    private string? RolCodigo => User.FindFirstValue(ClaimTypes.Role);
    private IReadOnlyCollection<string> Permisos => AppAccess.Permisos(User);

    private async Task<FM.OrigenDatos.Modelos.Catalogos.CatalogoCombosModelo> CombosAsync(CancellationToken ct)
    {
        var (_, c) = await _catalogos.ObtenerCombosAsync(ct);
        return c;
    }

    // Límites del Dropzone (los lee _AdjuntosInput).
    private void LimitesAdjuntos()
    {
        ViewData["MaxMb"] = _tickets.MaxMbAdjunto;
        ViewData["MaxCount"] = _tickets.MaxAdjuntosPorSubida;
    }

    // Callers: Views/Tickets/Crear.cshtml. API: TicketServicio.CrearAsync / sp_ticket_crear.
    // User: "Quitar prioridad y tipo... CORRECTIVO... Categoria opcional... Hasta 10 fotos... Ubicacion en 3 niveles"
    [HttpGet, RequierePermiso(Pantallas.TicketCrear)]
    public async Task<IActionResult> Crear(CancellationToken ct)
    {
        ViewData["Title"] = "Nuevo ticket";
        ViewBag.Combos = await CombosAsync(ct);
        LimitesAdjuntos();
        ViewData["MaxCount"] = Math.Min(10, _tickets.MaxAdjuntosPorSubida);
        ViewData["Accept"] = "image/*,video/*";
        ViewData["Label"] = "Fotos (hasta 10)";
        return View(new TicketCrearViewModel());
    }

    [HttpPost, ValidateAntiForgeryToken, RequierePermiso(Pantallas.TicketCrear)]
    [RequestSizeLimit(110_000_000)]
    [RequestFormLimits(MultipartBodyLengthLimit = 110_000_000)]
    public async Task<IActionResult> Crear(TicketCrearViewModel model, List<IFormFile>? adjuntos, CancellationToken ct)
    {
        ViewData["Title"] = "Nuevo ticket";
        var combos = await CombosAsync(ct);
        ViewBag.Combos = combos;
        LimitesAdjuntos();
        ViewData["MaxCount"] = Math.Min(10, _tickets.MaxAdjuntosPorSubida);
        ViewData["Accept"] = "image/*,video/*";
        ViewData["Label"] = "Fotos (hasta 10)";
        if (!ModelState.IsValid) return View(model);

        var tipoCorrectivo = combos.Tipos.FirstOrDefault(t => string.Equals(t.FcCodigo, "CORRECTIVO", StringComparison.OrdinalIgnoreCase));
        if (tipoCorrectivo == null)
        {
            TempData["Error"] = "No está configurado el tipo Correctivo";
            return View(model);
        }

        var resp = await _tickets.CrearAsync(UsuarioId, model.FiSucursalId, model.FiUbicacionId, model.FcUbicacionDetalle,
            model.FiActivoId, tipoCorrectivo.FiId, model.FiCategoriaId, null,
            model.FcDescripcion, null, ct, model.FiEdificioId, model.FiElementoId);

        if (!resp.FbSucces)
        {
            TempData["Error"] = resp.FcMensaje;
            return View(model);
        }

        var id = ExtraerId(resp.FjData, "ticket");
        var rechazados = new List<string>();
        if (id > 0 && adjuntos != null)
        {
            var validos = adjuntos.Where(x => x != null && x.Length > 0).ToList();
            var max = Math.Min(10, _tickets.MaxAdjuntosPorSubida);
            if (validos.Count > max)
            {
                rechazados.Add($"Solo se permiten {max} fotos por envío; se omitieron {validos.Count - max}.");
                validos = validos.Take(max).ToList();
            }
            foreach (var f in validos)
            {
                var r = await _tickets.SubirAdjuntoAsync(id, "SOLICITUD", f, UsuarioId, RolCodigo, ct);
                if (!r.FbSucces) rechazados.Add($"{Path.GetFileName(f.FileName)}: {r.FcMensaje}");
            }
        }

        if (rechazados.Count > 0)
            TempData["Error"] = "Ticket creado, pero algunas fotos no se guardaron. " + string.Join(" | ", rechazados);
        TempData["Exito"] = resp.FcMensaje;
        return id > 0 ? RedirectToAction(nameof(Detalle), new { id }) : RedirectToAction(nameof(Index));
    }

    // "+" de Ubicación en Crear para quien no tiene Catálogos (mig 171). Si el lugar ya existe, devuelve ese.
    [HttpPost, ValidateAntiForgeryToken, RequierePermiso(Pantallas.TicketCrear)]
    public async Task<IActionResult> NuevaUbicacion(int fiSucursalId, int? fiEdificioId, string? fcNombre, CancellationToken ct)
    {
        if (fiSucursalId <= 0)
            return Json(new { fbSucces = false, fcMensaje = "Primero seleccione la sucursal" });
        var resp = await _catalogos.UbicacionObtenerOCrearAsync(fiSucursalId, fiEdificioId, fcNombre ?? "", UsuarioId, ct);
        var u = resp.Datos.FirstOrDefault();
        if (!resp.FbSucces || u == null)
            return Json(new { fbSucces = false, fcMensaje = resp.FbSucces ? "No se pudo obtener el lugar" : resp.FcMensaje });
        return Json(new { fbSucces = true, fcMensaje = resp.FcMensaje, fiId = u.FiId, fcNombre = u.FcNombre });
    }

    // Pestañas de /Tickets (orden de la pantalla): primero las de trabajo y al final "Creados por mí".
    // La primera disponible es la que abre por defecto. El filtrado por vista y su permiso están en sp_ticket_listar_vista.
    public static readonly IReadOnlyList<(string Vista, string Titulo, string Corto)> Vistas = new[]
    {
        ("todos", "Todos los tickets", "Todos"),
        ("aprobar", "Tickets por aprobar", "Por aprobar"),
        ("atender", "Tickets por atender", "Por atender"),
        ("equipo", "Tickets de mi equipo", "Mi equipo"),
        ("asignados", "Tickets asignados a mí", "Asignados a mí"),
        ("creados", "Tickets creados por mí", "Creados por mí")
    };

    private static string? VistaValida(string? vista)
    {
        var v = (vista ?? "").Trim().ToLowerInvariant();
        // Nombres viejos (Exportar?modo=...) → vista nueva.
        v = v switch { "mios" => "creados", "bandeja" => "atender", "aprobacion" => "aprobar", _ => v };
        return Vistas.Any(x => x.Vista == v) ? v : null;
    }

    private bool TienePermisoTickets() =>
        User.Claims.Any(c => c.Type == AppAccess.PermisoClaim && c.Value.StartsWith("TICKET_", StringComparison.OrdinalIgnoreCase));

    /// <summary>Vista por defecto: la primera pestaña disponible (todos, aprobar, atender, equipo, asignados); si no tiene ninguna, "creados".</summary>
    private static string VistaPorDefecto(IEnumerable<string> disponibles)
    {
        var d = disponibles.ToList();
        return Vistas.Select(x => x.Vista).FirstOrDefault(d.Contains) ?? "creados";
    }

    private static TicketFiltro FiltroDe(string vista, TicketFiltro? filtro, string? estado)
    {
        switch (vista)
        {
            case "atender":
                return new TicketFiltro { FcEstadoCodigo = estado, FbSoloAbiertos = string.IsNullOrWhiteSpace(estado) };
            case "todos":
                filtro ??= new TicketFiltro();
                filtro.FiSolicitanteId = null;
                return filtro;
            default:
                return new TicketFiltro();
        }
    }

    // Enlaces viejos (menú anterior, correos, dashboard): redirigen a la pestaña equivalente.
    [HttpGet]
    public IActionResult Mios() => RedirectToAction(nameof(Index), new { vista = "creados" });

    [HttpGet]
    public IActionResult Bandeja(string? estado) => RedirectToAction(nameof(Index), new { vista = "atender", estado });

    [HttpGet]
    public IActionResult Aprobacion() => RedirectToAction(nameof(Index), new { vista = "aprobar" });

    /// <summary>Pantalla única de tickets con pestañas (?vista=creados|asignados|equipo|aprobar|atender|todos).</summary>
    [HttpGet]
    public async Task<IActionResult> Index(string? vista, string? estado, TicketFiltro filtro, CancellationToken ct)
    {
        if (!TienePermisoTickets()) return Forbid();

        var resumen = await _tickets.VistasAsync(UsuarioId, ct);
        if (!AppAccess.GestionaTickets(User))
            resumen = resumen.Where(x => !string.Equals(x.FcVista, "asignados", StringComparison.OrdinalIgnoreCase)).ToList();
        var disponibles = resumen.Where(x => x.FbDisponible).Select(x => x.FcVista).ToList();
        var v = VistaValida(vista);
        if (v == null || !disponibles.Contains(v))
        {
            if (!string.IsNullOrWhiteSpace(vista))
                TempData["Error"] = "No tiene acceso a esa vista de tickets.";
            v = VistaPorDefecto(disponibles);
            if (!string.IsNullOrWhiteSpace(vista)) return RedirectToAction(nameof(Index), new { vista = v });
        }

        var f = FiltroDe(v, filtro, estado);
        f.FiPagina = f.FiPagina <= 0 ? 1 : f.FiPagina;
        f.FiTamano = 200;
        ViewBag.Estado = estado;
        return await ListaAsync(v, f, resumen, ct);
    }

    /// <summary>Excel de una vista con los mismos filtros que la pantalla (todas las páginas); el SP valida el permiso.</summary>
    [HttpGet]
    public async Task<IActionResult> Exportar(string? vista, string? modo, TicketFiltro filtro, string? estado, CancellationToken ct)
    {
        var v = VistaValida(vista ?? modo);
        if (v == null) return NotFound();

        var f = FiltroDe(v, filtro, estado);
        var (cab, filas) = await _tickets.ListarParaExportarAsync(v, f, UsuarioId, ct: ct);
        if (!cab.FbSucces)
        {
            if (cab.FiCodigo is 401 or 403) return Forbid();
            TempData["Error"] = cab.FcMensaje;
            return RedirectToAction(nameof(Index), new { vista = v, estado });
        }

        var titulo = Vistas.First(x => x.Vista == v).Titulo + (string.IsNullOrWhiteSpace(estado) ? "" : $" ({estado})") + $" · {DateTime.Now:dd/MM/yyyy HH:mm}";
        var bytes = _exportacion.ExcelTickets(titulo, filas);
        var nombre = $"Tickets_{v}_{DateTime.Now:yyyyMMdd_HHmm}.xlsx";
        return File(bytes, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", nombre);
    }

    private async Task<IActionResult> ListaAsync(string vista, TicketFiltro filtro, List<TicketVistaResumenModelo> resumen, CancellationToken ct)
    {
        var titulo = vista == "creados" && !AppAccess.GestionaTickets(User)
            ? "Mis tickets"
            : Vistas.First(x => x.Vista == vista).Titulo;
        ViewData["Title"] = "Tickets";
        var resp = await _tickets.ListarAsync(vista, filtro, UsuarioId, ct);
        if (!resp.FbSucces) TempData["Error"] = resp.FcMensaje;
        // La lista trae los 200 más recientes: si se llenó, los pendientes viejos se piden aparte para que no se pierdan entre los cerrados.
        else if (resp.Datos.Count >= filtro.FiTamano && !filtro.FbSoloAbiertos)
        {
            filtro.FbSoloAbiertos = true;
            var abiertos = await _tickets.ListarAsync(vista, filtro, UsuarioId, ct);
            filtro.FbSoloAbiertos = false;
            if (abiertos.FbSucces) resp.Datos = abiertos.Datos.Concat(resp.Datos.Where(x => x.FbFinal)).ToList();
        }
        var vm = new TicketListaViewModel
        {
            Titulo = titulo,
            Modo = vista,
            Filtro = filtro,
            Items = resp.Datos,
            FjData = resp.FjData,
            Combos = await CombosAsync(ct),
            Vistas = resumen
        };
        return View("Index", vm);
    }

    [HttpGet]
    public async Task<IActionResult> Detalle(int id, CancellationToken ct)
    {
        var (det, acciones) = await _tickets.ObtenerAsync(id, UsuarioId, RolCodigo, ct, Permisos);
        if (!det.Cabecera.FbSucces || det.Ticket == null)
        {
            TempData["Error"] = det.Cabecera.FcMensaje;
            return RedirectToAction(nameof(Index));
        }

        ViewData["Title"] = det.Ticket.FcNumero;
        LimitesAdjuntos();
        ViewBag.PuedeEvidencia = TicketServicio.PuedeCargarEvidencia(RolCodigo);
        if (string.Equals(det.Ticket.FcEstadoCodigo, EstadosTicket.Resuelto, StringComparison.OrdinalIgnoreCase))
            ViewBag.DiasCierreAutomatico = await DiasCierreAutomaticoAsync(ct);
        if (TicketServicio.PuedeCambiarRecordatorioSla(RolCodigo))
            ViewBag.RecordatorioSla = await _tickets.ObtenerRecordatorioSlaAsync(id, ct);
        var adj =await _tickets.ListarAdjuntosAsync(id, null, UsuarioId, RolCodigo, ct);
        // Mig 133: motivos de rechazo y categorías contables (solo activos) para los modales de evaluar.
        var motivosRechazo = acciones.PuedeRechazar ? (await _catalogos.MotivoRechazoListarAsync(true, ct)).Datos : new List<FM.OrigenDatos.Modelos.Catalogos.CatalogoDescripcionModelo>();
        var categoriasContables = acciones.PuedeCambiarPrioridad ? (await _catalogos.CategoriaContableListarAsync(true, ct)).Datos : new List<FM.OrigenDatos.Modelos.Catalogos.CatalogoDescripcionModelo>();

        // Petición 2026-12-22: el solicitante solo ve el trabajo realizado. Los costos, materiales, presupuestos,
        // cotizaciones y órdenes de compra no se mandan a la vista (no basta con ocultarlos).
        var verCostos = AppAccess.VeCostos(User);
        ViewBag.VerCostos = verCostos;
        var adjuntos = adj.FbSucces ? adj.Datos : new List<AdjuntoModelo>();
        if (!verCostos)
        {
            det.Ticket.FnCostoManoObra = null;
            det.Ticket.FnCostoMateriales = null;
            det.Ticket.FnCostoProveedor = null;
            det.Materiales = new();
            det.Presupuestos = new();
            det.PresupuestoPasos = new();
            acciones.PresupuestoAprobadoMonto = null;
            acciones.PresupuestoLimiteNivel = null;
            adjuntos = adjuntos.Where(x => !VisibilidadCostos.EsEtapaConCostos(x.FcEtapa)).ToList();
            foreach (var h in det.Historial) h.FcComentario = VisibilidadCostos.SinMontos(h.FcComentario);
        }

        // "Asignarme": técnico ligado al usuario (Catálogos → Técnicos → Usuario del sistema).
        if (acciones.PuedeAsignar)
        {
            var mio = (await _catalogos.TecnicoListarAsync(true, null, ct)).Datos.FirstOrDefault(x => x.FiUsuarioId == UsuarioId);
            ViewBag.MiTecnicoId = mio?.FiId;
            ViewBag.MiTecnicoNombre = mio?.FcNombre;
        }

        return View(new TicketDetalleViewModel
        {
            MotivosRechazo = motivosRechazo,
            CategoriasContables = categoriasContables,
            Ticket = det.Ticket,
            Historial = det.Historial,
            Materiales = det.Materiales,
            Encuesta = det.Encuesta,
            Comentarios = det.Comentarios,
            Presupuestos = det.Presupuestos,
            PresupuestoPasos = det.PresupuestoPasos,
            Acciones = acciones,
            Combos = await CombosAsync(ct),
            Adjuntos = adjuntos
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CambiarEstado(int id, string estado, int? motivoEsperaId, int? motivoRechazoId, string? comentario, CancellationToken ct)
    {
        // Mig 133: al rechazar, el motivo viene del catálogo de motivos de rechazo.
        var motivo = string.Equals(estado, EstadosTicket.Rechazado, StringComparison.OrdinalIgnoreCase) ? motivoRechazoId : motivoEsperaId;
        var resp = await _tickets.CambiarEstadoAsync(id, estado, motivo, comentario, UsuarioId, RolCodigo, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Asignar(int id, string tipoResponsable, int? tecnicoId, int? proveedorId,
        string? proveedorSapCodigo, string? proveedorSapNombre, DateTime? fechaProgramada, CancellationToken ct)
    {
        var resp = await _tickets.AsignarAsync(id, tipoResponsable, tecnicoId, proveedorId, proveedorSapCodigo, proveedorSapNombre, fechaProgramada, UsuarioId, RolCodigo, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    // Autocompletar artículos SAP (OITM). Mín. 2 letras, máx. 30. Precio solo si hay lista de autoconsumo.
    // User: "Si la cadena no está configurada... 'SAP no está configurado'" / no mostrar precio de venta.
    [HttpGet]
    public async Task<IActionResult> BuscarArticulosSap(string? q, CancellationToken ct)
    {
        if (!AppAccess.VeCostos(User)) return StatusCode(StatusCodes.Status403Forbidden); // petición 2026-12-22: solicitante sin costos
        var r = await _sap.BuscarArticulosAsync(q, ct);
        if (!r.FbConfigurado)
            return Json(new { results = Array.Empty<object>(), error = r.FcMensaje ?? "SAP no está configurado", mostrarPrecio = false });
        var results = r.Datos.Select(a => new
        {
            id = a.FcCodigo,
            text = $"{a.FcCodigo} — {a.FcNombre} (stk {a.FnExistencia:0.##})",
            itemCode = a.FcCodigo,
            itemName = a.FcNombre,
            unidad = a.FcUnidad,
            existencia = a.FnExistencia,
            // Solo precio de autoconsumo; nunca AvgPrice/venta.
            precio = r.FbMostrarPrecio ? a.FnPrecioAutoconsumo : (decimal?)null
        });
        return Json(new { results, error = r.FcMensaje, mostrarPrecio = r.FbMostrarPrecio });
    }

    // Bodegas SAP del artículo elegido (OITW + OWHS), con existencia y costo. Solo lectura.
    [HttpGet]
    public async Task<IActionResult> BodegasArticuloSap(string? itemCode, CancellationToken ct)
    {
        if (!AppAccess.VeCostos(User)) return StatusCode(StatusCodes.Status403Forbidden); // petición 2026-12-22: solicitante sin costos
        var r = await _sap.BodegasArticuloAsync(itemCode, ct);
        var results = r.Datos.Select(b => new
        {
            codigo = b.FcCodigo,
            nombre = b.FcNombre,
            existencia = b.FnExistencia,
            costo = b.FnCostoPromedio
        });
        return Json(new { results, error = r.FbConfigurado ? r.FcMensaje : (r.FcMensaje ?? "SAP no está configurado") });
    }

    // Select2 AJAX: proveedores SAP (OCRD CardType=S).
    [HttpGet]
    public async Task<IActionResult> BuscarProveedoresSap(string? q, CancellationToken ct)
    {
        if (!AppAccess.VeCostos(User)) return StatusCode(StatusCodes.Status403Forbidden); // petición 2026-12-22: solicitante sin costos
        var r = await _sap.BuscarProveedoresAsync(q, ct);
        if (!r.FbConfigurado)
            return Json(new { results = Array.Empty<object>(), error = r.FcMensaje ?? "SAP no está configurado" });
        var results = r.Datos.Select(p => new
        {
            id = p.FcCodigo,
            text = $"{p.FcCodigo} — {p.FcNombre}",
            cardCode = p.FcCodigo,
            cardName = p.FcNombre
        });
        return Json(new { results, error = r.FcMensaje });
    }

    [HttpPost, ValidateAntiForgeryToken]
    // Reunión 2026-11-20: prioridad + categoría (opcional) en el mismo modal ("Establecer prioridad").
    public async Task<IActionResult> CambiarPrioridad(int id, int? prioridadId, int? categoriaId, int? categoriaContableId, CancellationToken ct)
    {
        // Mig 133: la categoría contable solo se toca si el formulario la envía.
        var resp = await _tickets.ClasificarAsync(id, prioridadId, categoriaId, UsuarioId, RolCodigo, ct,
            categoriaContableId, Request.HasFormContentType && Request.Form.ContainsKey("categoriaContableId"));
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> GuardarEjecucion(
        int id, DateTime? fechaInicio, DateTime? fechaFin, decimal? horasTrabajadas,
        decimal? costoManoObra, decimal? costoProveedor, string? diagnostico, string? causaRaiz,
        string? trabajoRealizado, string? accionesPreventivas, CancellationToken ct)
    {
        var resp = await _tickets.GuardarEjecucionAsync(id, fechaInicio, fechaFin, horasTrabajadas, costoManoObra, costoProveedor,
            diagnostico, causaRaiz, trabajoRealizado, accionesPreventivas, UsuarioId, RolCodigo, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    /// <summary>
    /// Guarda materiales del ticket. Preferido: <paramref name="materiales"/> = JSON lote
    /// [{"c":"COD","d":"desc","q":1,"u":"UND","p":0},...]. Bodega no se pide (Compras).
    /// </summary>
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> GuardarMaterial(
        int id, string? materiales,
        int? materialId, string? descripcion, decimal? cantidad, string? unidad, decimal? costoUnitario, string? codigoSap,
        CancellationToken ct)
    {
        RespuestaSp resp;
        if (!string.IsNullOrWhiteSpace(materiales))
        {
            resp = await _tickets.GuardarMaterialesLoteAsync(id, materiales, UsuarioId, RolCodigo, Permisos, ct);
        }
        else
        {
            // Compatibilidad: una sola fila (sin bodega).
            resp = await _tickets.GuardarMaterialAsync(materialId, id, descripcion ?? "", cantidad ?? 0, unidad, costoUnitario ?? 0, codigoSap, null, UsuarioId, RolCodigo, Permisos, ct);
        }
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> EliminarMaterial(int id, int materialId, CancellationToken ct)
    {
        var resp = await _tickets.EliminarMaterialAsync(materialId, id, UsuarioId, RolCodigo, Permisos, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    /// <summary>Pantalla de la encuesta: qué se pidió, qué se hizo, fotos y respuesta. Quien no puede responder va al detalle.</summary>
    [HttpGet]
    public async Task<IActionResult> Encuesta(int id, CancellationToken ct)
    {
        var (det, acciones) = await _tickets.ObtenerAsync(id, UsuarioId, RolCodigo, ct);
        if (!det.Cabecera.FbSucces || det.Ticket == null)
        {
            TempData["Error"] = det.Cabecera.FcMensaje;
            return RedirectToAction(nameof(Index));
        }
        if (!acciones.PuedeEncuesta) return RedirectToAction(nameof(Detalle), new { id });

        ViewData["Title"] = "Encuesta " + det.Ticket.FcNumero;
        ViewBag.DiasCierreAutomatico = await DiasCierreAutomaticoAsync(ct);
        var adj = await _tickets.ListarAdjuntosAsync(id, null, UsuarioId, RolCodigo, ct);
        return View(new TicketDetalleViewModel
        {
            Ticket = det.Ticket,
            Acciones = acciones,
            Adjuntos = adj.FbSucces ? adj.Datos : new List<AdjuntoModelo>()
        });
    }

    /// <summary>Aviso "si no responde en N días el ticket se cierra solo" (parámetro DIAS_CIERRE_AUTOMATICO).</summary>
    private async Task<int?> DiasCierreAutomaticoAsync(CancellationToken ct)
    {
        var par = await _catalogos.ParametroListarAsync(true, ct);
        var dias = par.FbSucces ? par.Datos.FirstOrDefault(p => p.FcClave == "DIAS_CIERRE_AUTOMATICO")?.FcValor : null;
        return int.TryParse(dias, out var n) && n > 0 ? n : null;
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Encuesta(int id, int calificacion, bool conforme, string? comentario, CancellationToken ct)
    {
        var resp = await _tickets.GuardarEncuestaAsync(id, calificacion, conforme, comentario, UsuarioId, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    /// <summary>Activa o desactiva el recordatorio diario de SLA vencido (ADMIN, JEFATURA, MANTENIMIENTO).</summary>
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> RecordatorioSla(int id, bool desactivar, CancellationToken ct)
    {
        var resp = await _tickets.CambiarRecordatorioSlaAsync(id, desactivar, UsuarioId, RolCodigo, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Eliminar(int id, CancellationToken ct)
    {
        var resp = await _tickets.EliminarAsync(id, UsuarioId, RolCodigo, ct);
        if (resp.FbSucces) TempData["Exito"] = resp.FcMensaje;
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Comentario(int id, string comentario, bool interno = false, CancellationToken ct = default)
    {
        var resp = await _tickets.AgregarComentarioAsync(id, comentario, interno, UsuarioId, RolCodigo, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    // Presupuesto del proveedor externo (mig 117): monto + cotización; jefatura aprueba o rechaza.
    [HttpPost, ValidateAntiForgeryToken, RequestSizeLimit(110_000_000)]
    public async Task<IActionResult> GuardarPresupuesto(int id, decimal monto, string? descripcion, IFormFile? cotizacion, CancellationToken ct)
    {
        var resp = await _tickets.GuardarPresupuestoAsync(id, monto, descripcion, cotizacion, UsuarioId, RolCodigo, Permisos, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken]
    // Aprobación escalonada (mig 118): accion = APROBAR, RECHAZAR o ESCALAR.
    public async Task<IActionResult> DecidirPresupuesto(int id, int presupuestoId, string? accion, string? comentario, CancellationToken ct)
    {
        var resp = await _tickets.DecidirPresupuestoAsync(id, presupuestoId, accion, comentario, UsuarioId, RolCodigo, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    /// <summary>
    /// Confirmación desde el correo (mig 140): GET muestra formulario; no decide.
    /// Callers: enlace del correo (PlantillaCorreo.UrlConfirmarPresupuesto). Views: ConfirmarPresupuesto.cshtml.
    /// User: "Al abrirlo muestra una página de confirmación (no aprueba con un GET)... Si el usuario no tiene sesión, que inicie sesión y vuelva."
    /// </summary>
    [HttpGet]
    public async Task<IActionResult> ConfirmarPresupuesto(string? token, CancellationToken ct)
    {
        ViewData["Title"] = "Confirmar presupuesto";
        var (cab, tk) = await _tickets.ObtenerTokenPresupuestoAsync(token, UsuarioId, ct);
        return View(new ConfirmarPresupuestoViewModel
        {
            Token = token ?? "",
            Cabecera = cab,
            Datos = tk
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ConfirmarPresupuesto(string? token, string? comentario, CancellationToken ct)
    {
        ViewData["Title"] = "Confirmar presupuesto";
        var resp = await _tickets.DecidirPresupuestoPorTokenAsync(token, comentario, UsuarioId, RolCodigo, ct);
        if (resp.FbSucces)
        {
            TempData["Exito"] = resp.FcMensaje;
            var idTicket = ExtraerId(resp.FjData, "ticket");
            if (idTicket > 0) return RedirectToAction(nameof(Detalle), new { id = idTicket });
            return RedirectToAction(nameof(Index));
        }

        // Validación (p. ej. comentario obligatorio): se mantiene el formulario con el error.
        var (cab, datos) = await _tickets.ObtenerTokenPresupuestoAsync(token, UsuarioId, ct);
        if (cab.FbSucces && datos != null && string.Equals(datos.FcEstadoToken, "OK", StringComparison.OrdinalIgnoreCase))
            TempData["Error"] = resp.FcMensaje;
        else
            cab = resp.FbSucces ? cab : resp;
        return View(new ConfirmarPresupuestoViewModel
        {
            Token = token ?? "",
            Cabecera = cab,
            Datos = datos,
            Comentario = comentario
        });
    }

    /// <summary>
    /// Envía Excel de materiales a Compras (mig 141).
    /// Callers: Views/Tickets/Detalle botón Enviar a compras.
    /// User: "Botón en el ticket Enviar a compras: genera Excel borrador... y lo envía por correo".
    /// </summary>
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> EnviarACompras(int id, CancellationToken ct)
    {
        var resp = await _tickets.EnviarMaterialesAComprasAsync(id, UsuarioId, RolCodigo, Permisos, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    /// <summary>Mig 162: un jefe autoriza volver a enviar la lista a Compras.</summary>
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> AutorizarReenvioCompras(int id, string? motivo, CancellationToken ct)
    {
        var resp = await _tickets.AutorizarReenvioComprasAsync(id, motivo, UsuarioId, RolCodigo, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken, RequestSizeLimit(110_000_000)]
    public async Task<IActionResult> SubirAdjunto(int id, string etapa, IFormFile archivo, CancellationToken ct)
    {
        var resp = await _tickets.SubirAdjuntoAsync(id, etapa, archivo, UsuarioId, RolCodigo, ct, Permisos);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    private static int ExtraerId(string? fjData, string clave)
    {
        if (string.IsNullOrWhiteSpace(fjData)) return 0;
        try
        {
            using var doc = System.Text.Json.JsonDocument.Parse(fjData);
            if (doc.RootElement.TryGetProperty(clave, out var el))
            {
                if (el.ValueKind == System.Text.Json.JsonValueKind.Number && el.TryGetInt32(out var n)) return n;
                if (el.ValueKind == System.Text.Json.JsonValueKind.String && int.TryParse(el.GetString(), out var s)) return s;
            }
        }
        catch { /* ignore */ }
        return 0;
    }
}
