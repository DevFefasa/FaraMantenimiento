using System.Security.Claims;
using FaraMantenimiento.Helpers;
using FaraMantenimiento.ViewModels.Montacargas;
using FM.OrigenDatos.Modelos.Montacargas;
using FM.Programacion.Constantes;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.Controllers;

// Callers: UI /Montacargas (menú Montacargas)
// API: Index (registros), Nuevo (GET/POST), Detalle, Equipos, CrearEquipo, EditarEquipo, GuardarEquipo, ActivarEquipo
// Fotos: Foto (descarga validada por registro). Solicitudes (mig 155): Solicitudes, Solicitud, SolicitudEstado.
// Permisos: MONTACARGAS (llenar y ver los propios); MONTACARGAS_GESTION (ver todos y administrar equipos);
//           MONTACARGAS_REVISION (ver todas las solicitudes y cambiar su estado).

[Authorize]
[RequierePermiso(Pantallas.Montacargas, Pantallas.MontacargasGestion, Pantallas.MontacargasRevision)]
public class MontacargasController : Controller
{
    private readonly MontacargasServicio _montacargas;
    private readonly CatalogoServicio _catalogos;
    private readonly TicketServicio _tickets;

    public MontacargasController(MontacargasServicio montacargas, CatalogoServicio catalogos, TicketServicio tickets)
    {
        _montacargas = montacargas;
        _catalogos = catalogos;
        _tickets = tickets;
    }

    private int UsuarioId => AppAccess.UsuarioId(User) ?? 0;
    private string? RolCodigo => User.FindFirstValue(ClaimTypes.Role);
    private bool EsGestion => AppAccess.TienePermiso(User, Pantallas.MontacargasGestion);
    private bool EsRevision => AppAccess.TienePermiso(User, Pantallas.MontacargasRevision);
    private string NombreUsuario => User.FindFirstValue(AppAccess.NombreClaim) ?? User.Identity?.Name ?? "";

    // ================= Registros =================

    [HttpGet]
    public async Task<IActionResult> Index(DateTime? desde, DateTime? hasta, int? sucursalId, int? montacargasId, string? tipo, CancellationToken ct)
    {
        ViewData["Title"] = "Registros de montacargas";
        var d = desde ?? DateTime.Today.AddDays(-30);
        var h = hasta ?? DateTime.Today;
        var resp = await _montacargas.RegistroListarAsync(d, h, sucursalId, montacargasId, tipo, EsGestion ? null : UsuarioId, ct);
        var (_, combos) = await _catalogos.ObtenerCombosAsync(ct);
        var vm = new MontacargasListaViewModel
        {
            Desde = d, Hasta = h, SucursalId = sucursalId, MontacargasId = montacargasId, Tipo = tipo,
            VeTodos = EsGestion,
            Registros = resp.FbSucces ? resp.Datos : new(),
            Equipos = (await _montacargas.ListarAsync(null, soloActivos: true, ct)).Datos,
            Sucursales = combos.Sucursales
        };
        if (!resp.FbSucces) TempData["Error"] = resp.FcMensaje;
        return View(vm);
    }

    [HttpGet]
    [RequierePermiso(Pantallas.Montacargas)]
    public async Task<IActionResult> Nuevo(int? montacargasId, CancellationToken ct)
    {
        ViewData["Title"] = "Nuevo registro de montacargas";
        var vm = new MontacargasRegistroViewModel { FiMontacargasId = montacargasId ?? 0 };
        await CargarPantallaAsync(vm, ct);
        return View(vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.Montacargas)]
    [RequestSizeLimit(120 * 1024 * 1024)]
    public async Task<IActionResult> Nuevo(MontacargasRegistroViewModel vm, List<IFormFile>? fotos, CancellationToken ct)
    {
        var e = new MontacargasRegistroEntrada
        {
            FiMontacargasId = vm.FiMontacargasId,
            FcTipo = vm.FcTipo ?? "",
            FcTurno = vm.FcTurno ?? "",
            FnHorometro = vm.FnHorometro,
            FcObservaciones = vm.FcObservaciones
        };
        switch (e.FcTipo)
        {
            case MontacargasTipos.Inspeccion:
                e.Respuestas = vm.Chk.Where(kv => !string.IsNullOrWhiteSpace(kv.Value)).ToDictionary(kv => kv.Key, kv => kv.Value.Trim().ToUpperInvariant());
                e.FbAnomalia = vm.FbAnomalia switch { "1" => true, "0" => false, _ => null };
                e.FcDescripcionFalla = e.FbAnomalia == true ? vm.FcDescripcionFalla : null;
                e.FcDetalleRuido = vm.FcDetalleRuido;
                e.FcResultado = vm.FcResultado;
                break;
            case MontacargasTipos.Anomalia:
                e.Respuestas = vm.Zonas.Distinct().ToDictionary(z => z, _ => "SI");
                e.FcDescripcionFalla = vm.FcDescripcionAnomalia;
                e.FcPuedeOperar = vm.FcPuedeOperar;
                break;
            case MontacargasTipos.Gas:
                e.FnLibrasGas = vm.FnLibrasGas;
                e.FbCondicionInsegura = vm.FbCondicionInsegura switch { "1" => true, "0" => false, _ => null };
                break;
            case MontacargasTipos.Salida:
            case MontacargasTipos.Recepcion:
                e.FiMotivoTrasladoId = vm.FiMotivoTrasladoId;
                e.FiSucursalOrigenId = vm.FiSucursalOrigenId;
                e.FcAreaOrigen = vm.FcAreaOrigen;
                e.FiSucursalDestinoId = vm.FiSucursalDestinoId;
                e.FcAreaDestino = vm.FcAreaDestino;
                e.FcResponsable = vm.FcResponsable;
                e.FiCondicionId = vm.FiCondicionId;
                e.FcAutoriza = vm.FcAutoriza;
                break;
        }

        var res = await _montacargas.RegistroGuardarAsync(e, fotos, UsuarioId, RolCodigo, ct);
        if (!res.Respuesta.FbSucces)
        {
            TempData["Error"] = res.Respuesta.FcMensaje;
            ViewData["Title"] = "Nuevo registro de montacargas";
            await CargarPantallaAsync(vm, ct);
            return View(vm);
        }

        var msg = "Registro guardado correctamente.";
        if (!string.IsNullOrWhiteSpace(res.SolicitudNumero)) msg += $" Se creó la solicitud {res.SolicitudNumero}.";
        if (res.TicketId is > 0) msg += " Se creó un ticket de mantenimiento por la falla reportada.";
        TempData["Exito"] = msg;
        if (!string.IsNullOrWhiteSpace(res.Aviso)) TempData["Error"] = res.Aviso;
        return RedirectToAction(nameof(Detalle), new { id = res.RegistroId });
    }

    [HttpGet]
    public async Task<IActionResult> Detalle(int id, CancellationToken ct)
    {
        var r = await _montacargas.RegistroObtenerAsync(id, ct);
        if (!r.Cabecera.FbSucces || r.Registro == null)
        {
            TempData["Error"] = r.Cabecera.FcMensaje;
            return RedirectToAction(nameof(Index));
        }
        if (!EsGestion && !EsRevision && r.Registro.FiUsuarioId != UsuarioId) return Forbid();
        ViewData["Title"] = $"Registro de montacargas #{id}";
        return View(new MontacargasDetalleViewModel
        {
            Registro = r.Registro,
            Detalle = r.Detalle,
            Fotos = await _montacargas.FotosAsync(id, ct),
            Solicitud = await _montacargas.SolicitudPorRegistroAsync(id, ct)
        });
    }

    /// <summary>Descarga/visualiza una foto o video del registro. Valida que el adjunto sea de MONTACARGAS y que el
    /// usuario pueda ver ese registro (dueño, gestión o revisión). No abre la descarga de adjuntos de tickets.</summary>
    [HttpGet]
    public async Task<IActionResult> Foto(int id, CancellationToken ct)
    {
        var (cab, adj, ruta) = await _montacargas.FotoParaDescargaAsync(id, UsuarioId, EsGestion, EsRevision, ct);
        if (cab.FiCodigo is 401 or 403) return Forbid();
        if (!cab.FbSucces || adj == null || ruta == null) return NotFound();
        return PhysicalFile(ruta, AdjuntoServicio.MimeDescarga(adj), adj.FcNombreOriginal);
    }

    // ================= Solicitudes (mig 155) =================

    [HttpGet]
    public async Task<IActionResult> Solicitudes(int? estadoId, int? sucursalId, int? montacargasId, DateTime? desde, DateTime? hasta, CancellationToken ct)
    {
        ViewData["Title"] = "Montacargas · solicitudes";
        var veTodas = EsRevision;
        var resp = await _montacargas.SolicitudListarAsync(estadoId, sucursalId, montacargasId, desde, hasta, veTodas ? null : UsuarioId, ct);
        var (_, combos) = await _catalogos.ObtenerCombosAsync(ct);
        var vm = new MontacargasSolicitudesViewModel
        {
            EstadoId = estadoId, SucursalId = sucursalId, MontacargasId = montacargasId, Desde = desde, Hasta = hasta,
            VeTodas = veTodas,
            Solicitudes = resp.FbSucces ? resp.Datos : new(),
            Estados = await _montacargas.EstadosAsync(ct),
            Equipos = (await _montacargas.ListarAsync(null, soloActivos: false, ct)).Datos,
            Sucursales = combos.Sucursales
        };
        if (!resp.FbSucces) TempData["Error"] = resp.FcMensaje;
        return View(vm);
    }

    [HttpGet]
    public async Task<IActionResult> Solicitud(int id, CancellationToken ct)
    {
        var r = await _montacargas.SolicitudObtenerAsync(id, ct);
        if (!r.Cabecera.FbSucces || r.Solicitud == null)
        {
            TempData["Error"] = r.Cabecera.FcMensaje;
            return RedirectToAction(nameof(Solicitudes));
        }
        if (!EsRevision && r.Solicitud.FiOperadorId != UsuarioId) return Forbid();

        var reg = await _montacargas.RegistroObtenerAsync(r.Solicitud.FiRegistroId, ct);
        var puedeRevisar = EsRevision;
        var transiciones = new List<MontacargasEstadoModelo>();
        if (puedeRevisar)
        {
            var siguientes = MontacargasSolicitudEstados.Siguientes(r.Solicitud.FcEstadoCodigo);
            var estados = await _montacargas.EstadosAsync(ct);
            transiciones = siguientes
                .Select(c => estados.FirstOrDefault(x => string.Equals(x.FcCodigo, c, StringComparison.OrdinalIgnoreCase)))
                .Where(x => x != null).Select(x => x!).ToList();
        }

        ViewData["Title"] = $"Solicitud {r.Solicitud.FcNumero}";
        return View(new MontacargasSolicitudViewModel
        {
            Solicitud = r.Solicitud,
            Bitacora = r.Bitacora,
            Registro = reg.Cabecera.FbSucces ? reg.Registro : null,
            Detalle = reg.Cabecera.FbSucces ? reg.Detalle : new(),
            Fotos = await _montacargas.FotosAsync(r.Solicitud.FiRegistroId, ct),
            Transiciones = transiciones,
            PuedeRevisar = puedeRevisar
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasRevision)]
    public async Task<IActionResult> SolicitudEstado(int id, string? estado, string? comentario, CancellationToken ct)
    {
        var resp = await _montacargas.SolicitudEstadoAsync(id, estado, comentario, UsuarioId, EsRevision, ct);
        TempData[resp.FbSucces ? "Exito" : "Error"] = resp.FcMensaje;
        return RedirectToAction(nameof(Solicitud), new { id });
    }

    private async Task CargarPantallaAsync(MontacargasRegistroViewModel vm, CancellationToken ct)
    {
        vm.Equipos = (await _montacargas.ListarAsync(null, soloActivos: true, ct)).Datos;
        vm.Opciones = await _montacargas.OpcionesAsync(ct);
        var (_, combos) = await _catalogos.ObtenerCombosAsync(ct);
        vm.Sucursales = combos.Sucursales;
        vm.OperadorNombre = NombreUsuario;
        ViewData["MaxMb"] = _tickets.MaxMbAdjunto;
        ViewData["MaxCount"] = _tickets.MaxAdjuntosPorSubida;
    }

    // ================= Equipos =================

    [HttpGet]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> Equipos(CancellationToken ct)
    {
        ViewData["Title"] = "Montacargas · equipos";
        var resp = await _montacargas.ListarAsync(null, soloActivos: false, ct);
        return View(resp.Datos);
    }

    [HttpGet]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> CrearEquipo(CancellationToken ct)
    {
        ViewData["Title"] = "Nuevo montacargas";
        ViewBag.Combos = (await _catalogos.ObtenerCombosAsync(ct)).Combos;
        var vm = new MontacargasEquipoViewModel();
        return Request.EsModal() ? PartialView("_FormularioEquipo", vm) : View("FormularioEquipo", vm);
    }

    [HttpGet]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> EditarEquipo(int id, CancellationToken ct)
    {
        var m = await _montacargas.ObtenerAsync(id, ct);
        if (m == null)
        {
            TempData["Error"] = "El montacargas no existe";
            return RedirectToAction(nameof(Equipos));
        }
        ViewData["Title"] = "Editar montacargas";
        ViewBag.Combos = (await _catalogos.ObtenerCombosAsync(ct)).Combos;
        var vm = new MontacargasEquipoViewModel
        {
            FiId = m.FiId, FcCodigo = m.FcCodigo, FcNombre = m.FcNombre, FiSucursalId = m.FiSucursalId,
            FiUbicacionId = m.FiUbicacionId, FiActivoId = m.FiActivoId, FcMarca = m.FcMarca, FcModelo = m.FcModelo,
            FnHorometro = m.FnHorometro
        };
        return Request.EsModal() ? PartialView("_FormularioEquipo", vm) : View("FormularioEquipo", vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> GuardarEquipo(MontacargasEquipoViewModel vm, CancellationToken ct)
    {
        var resp = await _montacargas.GuardarAsync(vm.FiId, vm.FcCodigo, vm.FcNombre, vm.FiSucursalId, vm.FiUbicacionId,
            vm.FiActivoId, vm.FcMarca, vm.FcModelo, vm.FnHorometro, UsuarioId, ct);
        if (Request.EsModal()) return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
        TempData[resp.FbSucces ? "Exito" : "Error"] = resp.FcMensaje;
        return RedirectToAction(nameof(Equipos));
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> ActivarEquipo(int id, bool activo, CancellationToken ct)
    {
        var resp = await _montacargas.ActivarAsync(id, activo, UsuarioId, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }
}
