using System.Text.Json;
using FaraMantenimiento.Helpers;
using FaraMantenimiento.ViewModels.Preventivos;
using FM.OrigenDatos.Modelos.Preventivos;
using FM.Programacion.Constantes;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.Controllers;

// Callers: UI /Preventivos; Views/Preventivos/*
// API: Index, Calendario, Crear, Editar, Guardar, Activar, GenerarAhora, CargaAnual, PreviewAnual, ConfirmarAnual

[Authorize]
[RequierePermiso(Pantallas.Preventivos)]
public class PreventivosController : Controller
{
    private readonly PreventivoServicio _preventivos;
    private readonly CatalogoServicio _catalogos;

    public PreventivosController(PreventivoServicio preventivos, CatalogoServicio catalogos)
    {
        _preventivos = preventivos;
        _catalogos = catalogos;
    }

    private int UsuarioId => AppAccess.UsuarioId(User) ?? 0;

    private async Task<FM.OrigenDatos.Modelos.Catalogos.CatalogoCombosModelo> CombosAsync(CancellationToken ct)
    {
        var (_, c) = await _catalogos.ObtenerCombosAsync(ct);
        return c;
    }

    [HttpGet]
    public async Task<IActionResult> Index(int? sucursalId, CancellationToken ct)
    {
        ViewData["Title"] = "Planes preventivos";
        var resp = await _preventivos.ListarAsync(sucursalId, soloActivos: false, ct);
        var vm = new PreventivoListaViewModel
        {
            SucursalId = sucursalId,
            Planes = resp.Datos,
            Combos = await CombosAsync(ct)
        };
        return View(vm);
    }

    [HttpGet]
    public async Task<IActionResult> Calendario(int? anio, int? mes, int? sucursalId, CancellationToken ct)
    {
        var hoy = DateTime.Today;
        var y = anio ?? hoy.Year;
        var m = mes ?? hoy.Month;
        if (m < 1) { m = 12; y--; }
        if (m > 12) { m = 1; y++; }
        var desde = new DateTime(y, m, 1);
        var hasta = desde.AddMonths(1).AddDays(-1);
        ViewData["Title"] = "Calendario preventivo";
        var cal = await _preventivos.CalendarioAsync(desde, hasta, ct);
        var (cabCumpl, resumen, detalle) = await _preventivos.CumplimientoAsync(desde, hasta, sucursalId, ct);
        var estados = (await _catalogos.EstadoListarAsync(true, ct)).Datos;
        var vm = new PreventivoCalendarioViewModel
        {
            Anio = y, Mes = m, Desde = desde, Hasta = hasta, SucursalId = sucursalId,
            Eventos = cal.FbSucces ? cal.Datos : Array.Empty<PreventivoCalendarioItemModelo>(),
            Cumplimiento = cabCumpl.FbSucces ? resumen : new(),
            CumplimientoDetalle = cabCumpl.FbSucces ? detalle : new(),
            Combos = await CombosAsync(ct),
            EstadosLeyenda = estados
        };
        return View(vm);
    }

    [HttpGet]
    public async Task<IActionResult> Crear(CancellationToken ct)
    {
        var vm = new PreventivoGuardarViewModel
        {
            FdProximaFecha = DateTime.Today.AddDays(7),
            FiFrecuenciaDias = 30, FiVecesAnio = 12, FiDuracionDias = 1,
            FiDiasAnticipacion = 7, FiAnioPlan = DateTime.Today.Year
        };
        ViewBag.Combos = await CombosAsync(ct);
        ViewData["Title"] = "Nuevo plan";
        return Request.EsModal() ? PartialView("_FormularioPlan", vm) : View("Formulario", vm);
    }

    [HttpGet]
    public async Task<IActionResult> Editar(int id, CancellationToken ct)
    {
        var det = await _preventivos.ObtenerAsync(id, ct);
        if (!det.Cabecera.FbSucces || det.Plan == null)
        {
            TempData["Error"] = det.Cabecera.FcMensaje ?? "Plan no encontrado";
            return RedirectToAction(nameof(Index));
        }
        var p = det.Plan;
        var vm = new PreventivoGuardarViewModel
        {
            FiId = p.FiId, FcNombre = p.FcNombre, FiActivoId = p.FiActivoId, FiSucursalId = p.FiSucursalId,
            FiUbicacionId = p.FiUbicacionId, FiCategoriaId = p.FiCategoriaId, FiPrioridadId = p.FiPrioridadId,
            FcDescripcion = p.FcDescripcion, FiFrecuenciaDias = p.FiFrecuenciaDias,
            FiVecesAnio = p.FiVecesAnio > 0 ? p.FiVecesAnio : Math.Max(1, 365 / Math.Max(1, p.FiFrecuenciaDias)),
            FiDuracionDias = p.FiDuracionDias > 0 ? p.FiDuracionDias : 1,
            FdFechaInicio = p.FdFechaInicio, FiAnioPlan = p.FiAnioPlan, FcPaquete = p.FcPaquete,
            FdProximaFecha = p.FdProximaFecha, FiDiasAnticipacion = p.FiDiasAnticipacion,
            FiTecnicoId = p.FiTecnicoId, FiProveedorId = p.FiProveedorId
        };
        ViewBag.Combos = await CombosAsync(ct);
        ViewData["Title"] = "Editar plan";
        return Request.EsModal() ? PartialView("_FormularioPlan", vm) : View("Formulario", vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Guardar(PreventivoGuardarViewModel model, CancellationToken ct)
    {
        if (!ModelState.IsValid)
        {
            if (Request.EsModal())
                return Json(new { FiCodigo = 400, FcMensaje = "Datos incompletos", FbSucces = false });
            ViewBag.Combos = await CombosAsync(ct);
            ViewData["Title"] = model.FiId is > 0 ? "Editar plan" : "Nuevo plan";
            return View("Formulario", model);
        }
        var freq = model.FiFrecuenciaDias > 0 ? model.FiFrecuenciaDias : Math.Max(1, 365 / Math.Max(1, model.FiVecesAnio));
        var resp = await _preventivos.GuardarAsync(
            model.FiId, model.FcNombre, model.FiActivoId, model.FiSucursalId, model.FiUbicacionId,
            model.FiCategoriaId, model.FiPrioridadId, model.FcDescripcion, freq,
            model.FiVecesAnio, model.FiDuracionDias, model.FdFechaInicio, model.FiAnioPlan, model.FcPaquete,
            model.FdProximaFecha, model.FiDiasAnticipacion, model.FiTecnicoId, model.FiProveedorId,
            UsuarioId, ct);
        if (Request.EsModal())
            return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
        if (resp.FbSucces) { TempData["Exito"] = resp.FcMensaje; return RedirectToAction(nameof(Index)); }
        TempData["Error"] = resp.FcMensaje;
        ViewBag.Combos = await CombosAsync(ct);
        ViewData["Title"] = model.FiId is > 0 ? "Editar plan" : "Nuevo plan";
        return View("Formulario", model);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Activar(int id, bool activo, CancellationToken ct)
    {
        var resp = await _preventivos.ActivarAsync(id, activo, UsuarioId, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> GenerarAhora(CancellationToken ct)
    {
        var resp = await _preventivos.GenerarTicketsAsync(UsuarioId, DateTime.Today, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }

    [HttpGet]
    public async Task<IActionResult> CargaAnual(CancellationToken ct)
    {
        ViewData["Title"] = "Carga anual de preventivos";
        var anio = DateTime.Today.Month >= 11 ? DateTime.Today.Year + 1 : DateTime.Today.Year;
        return View(new PreventivoCargaAnualViewModel
        {
            FiAnio = anio,
            FdFechaInicio = new DateTime(anio, 1, 2),
            FiVecesAnio = 4, FiDuracionDias = 1, FiDiasAnticipacion = 7,
            Combos = await CombosAsync(ct)
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> PreviewAnual(PreventivoCargaAnualViewModel model, CancellationToken ct)
    {
        ViewData["Title"] = "Carga anual de preventivos";
        model.Combos = await CombosAsync(ct);
        if (!ModelState.IsValid) return View("CargaAnual", model);

        var activosLista = await _catalogos.ActivoListarAsync(true, model.FiSucursalId, model.FiCategoriaId, ct);
        var activos = (activosLista.FbSucces ? activosLista.Datos : new List<FM.OrigenDatos.Modelos.Catalogos.ActivoModelo>())
            .Select(a => new FM.OrigenDatos.Modelos.Catalogos.CatalogoItemModelo
            {
                FiId = a.FiId, FcNombre = a.FcNombre, FiSucursalId = a.FiSucursalId,
                FiUbicacionId = a.FiUbicacionId, FiCategoriaId = a.FiCategoriaId
            }).ToList();
        var (cab, unidades) = await _preventivos.PreviewAnualAsync(
            model.FiAnio, model.FdFechaInicio, model.FiVecesAnio, model.FiDuracionDias,
            model.FiSucursalId, model.FiCategoriaId, model.FiActivoId, model.FbPaqueteCategoria,
            model.FcNombre, model.FcPaquete, model.FiTecnicoId, activos, ct);
        if (!cab.FbSucces) { TempData["Error"] = cab.FcMensaje; return View("CargaAnual", model); }

        model.Preview = unidades;
        model.PreviewJson = JsonSerializer.Serialize(unidades.Select(u => new
        {
            u.FiActivoId, u.FcActivoNombre, u.FiUbicacionId, u.FcNombre,
            Fechas = u.Fechas.Select(f => f.ToString("yyyy-MM-dd")).ToList(),
            u.Avisos
        }));
        TempData["Exito"] = $"Vista previa: {unidades.Count} unidad(es), {unidades.Sum(x => x.Fechas.Count)} visita(s). Revise y confirme.";
        return View("CargaAnual", model);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ConfirmarAnual(PreventivoCargaAnualViewModel model, CancellationToken ct)
    {
        ViewData["Title"] = "Carga anual de preventivos";
        model.Combos = await CombosAsync(ct);
        var unidades = new List<PreventivoPreviewUnidadModelo>();
        try
        {
            using var doc = JsonDocument.Parse(string.IsNullOrWhiteSpace(model.PreviewJson) ? "[]" : model.PreviewJson);
            foreach (var el in doc.RootElement.EnumerateArray())
            {
                var u = new PreventivoPreviewUnidadModelo
                {
                    FiActivoId = el.TryGetProperty("FiActivoId", out var a) && a.ValueKind is JsonValueKind.Number ? a.GetInt32() : null,
                    FcActivoNombre = el.TryGetProperty("FcActivoNombre", out var an) && an.ValueKind == JsonValueKind.String ? an.GetString() : null,
                    FiUbicacionId = el.TryGetProperty("FiUbicacionId", out var ub) && ub.ValueKind is JsonValueKind.Number ? ub.GetInt32() : null,
                    FcNombre = el.TryGetProperty("FcNombre", out var n) && n.ValueKind == JsonValueKind.String ? (n.GetString() ?? "") : ""
                };
                if (el.TryGetProperty("Fechas", out var fs) && fs.ValueKind == JsonValueKind.Array)
                {
                    foreach (var f in fs.EnumerateArray())
                        if (DateTime.TryParse(f.GetString(), out var dt)) u.Fechas.Add(dt.Date);
                }
                unidades.Add(u);
            }
        }
        catch
        {
            TempData["Error"] = "La vista previa expiró. Genérela de nuevo antes de confirmar.";
            return View("CargaAnual", model);
        }

        model.Preview = unidades;
        var resp = await _preventivos.ConfirmarAnualAsync(
            model.FiAnio, model.FdFechaInicio, model.FiVecesAnio, model.FiDuracionDias, model.FiDiasAnticipacion,
            model.FiSucursalId, model.FiCategoriaId, model.FiPrioridadId, model.FcDescripcion,
            model.FbPaqueteCategoria ? (model.FcPaquete ?? model.FcNombre) : model.FcPaquete,
            model.FiTecnicoId, model.FiProveedorId, unidades, UsuarioId, ct);
        if (resp.FbSucces) { TempData["Exito"] = resp.FcMensaje; return RedirectToAction(nameof(Index)); }
        TempData["Error"] = resp.FcMensaje;
        return View("CargaAnual", model);
    }
}
