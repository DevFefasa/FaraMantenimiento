using System.Security.Claims;
using FaraMantenimiento.Helpers;
using FaraMantenimiento.ViewModels.Montacargas;
using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Catalogos;
using FM.OrigenDatos.Modelos.Montacargas;
using FM.Programacion.Constantes;
using FM.Programacion.Servicios;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FaraMantenimiento.Controllers;

// Callers: UI /Montacargas (menú Montacargas)
// API: Index (registros), Nuevo (GET/POST), Detalle, Equipos, CrearEquipo, EditarEquipo, GuardarEquipo, ActivarEquipo
// Fotos: Foto (descarga validada por registro). Solicitudes (mig 155): Solicitudes, Solicitud, SolicitudEstado.
// Permisos (mig 157): MONTACARGAS (llenar y ver los propios); MONTACARGAS_REVISION (encargado: registros y solicitudes de su
//           sucursal, o todas si no tiene sucursal; cambia el estado); MONTACARGAS_GESTION (gerente: todas las sucursales y equipos);
//           MONTACARGAS_USUARIOS (gerente: crea y administra operadores y encargados).
// El alcance (qué registros/solicitudes ve) lo calcula y valida CADA SP en la BD con el id del usuario en sesión (se pasa
// siempre); aquí no se filtra por dueño ni se confía en nada que mande el navegador. 404 del SP => NotFound(); 403 => Forbid().
// Usuarios: Usuarios, Usuario (GET), GuardarUsuario, ActivarUsuario, RestablecerClave.

[Authorize]
[RequierePermiso(Pantallas.Montacargas, Pantallas.MontacargasGestion, Pantallas.MontacargasRevision, Pantallas.MontacargasUsuarios)]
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
    private string? Ip => HttpContext.Connection.RemoteIpAddress?.ToString();
    private string NombreUsuario => User.FindFirstValue(AppAccess.NombreClaim) ?? User.Identity?.Name ?? "";

    /// <summary>Para el menú y las vistas: botones/enlaces de Equipos y Usuarios. El control real está en cada acción y en los SP.</summary>
    public override void OnActionExecuting(Microsoft.AspNetCore.Mvc.Filters.ActionExecutingContext context)
    {
        ViewBag.PuedeUsuarios = AppAccess.TienePermiso(User, Pantallas.MontacargasUsuarios);
        ViewBag.PuedeGestion = AppAccess.TienePermiso(User, Pantallas.MontacargasGestion);
        base.OnActionExecuting(context);
    }

    /// <summary>Alcance del usuario en sesión (lo calcula la BD). Sin acceso: 401/403 => Forbid().</summary>
    private async Task<(MontacargasAlcanceModelo? Alcance, IActionResult? Error)> ObtenerAlcanceAsync(CancellationToken ct)
    {
        var r = await _montacargas.AlcanceAsync(UsuarioId, ct);
        if (r.FbSucces && r.Datos.FirstOrDefault() is { } a) return (a, null);
        return (null, r.FiCodigo is 401 or 403 ? Forbid() : StatusCode(StatusCodes.Status500InternalServerError));
    }

    /// <summary>Respuesta de un SP de lectura: 404 => NotFound(); 401/403 => Forbid(); otro fallo => null (lo maneja el llamador).</summary>
    private IActionResult? ErrorDeLectura(RespuestaSp cab)
    {
        if (cab.FbSucces) return null;
        return cab.FiCodigo switch
        {
            404 => NotFound(),
            401 or 403 => Forbid(),
            _ => null
        };
    }

    /// <summary>Lista propia del módulo, en su orden (mig 164). Filtros (incluirInactivas): todas, las inactivas marcadas.
    /// Formularios: solo activas, más la actual del registro si quedó inactiva (para no perderla al editar).
    /// Si la migración 164 aún no corre, usa el catálogo general.</summary>
    private async Task<List<CatalogoItemModelo>> SucursalesModuloAsync(bool incluirInactivas, int? actualId, CancellationToken ct)
    {
        var lista = await _montacargas.SucursalesAsync(ct);
        if (lista.Count == 0) return (await _catalogos.ObtenerCombosAsync(ct)).Combos.Sucursales;
        return lista.Where(s => s.FbActivo || incluirInactivas || s.FiId == actualId)
            .Select(s => new CatalogoItemModelo
            {
                FiId = s.FiId, FcCodigo = s.FcCodigo, FiRegionId = s.FiRegionId, FiOrden = s.FiOrden,
                FcNombre = s.FbActivo ? s.FcNombre : s.FcNombre + " (inactiva)"
            }).ToList();
    }

    private static List<CatalogoItemModelo> SucursalesDelAlcance(List<CatalogoItemModelo> todas, MontacargasAlcanceModelo a) =>
        a.FiSucursalId is > 0 ? todas.Where(s => s.FiId == a.FiSucursalId).ToList() : todas;

    // ================= Registros =================

    [HttpGet]
    public async Task<IActionResult> Index(DateTime? desde, DateTime? hasta, int? sucursalId, int? montacargasId, string? tipo, CancellationToken ct)
    {
        ViewData["Title"] = "Registros de montacargas";
        var (alcance, errAlcance) = await ObtenerAlcanceAsync(ct);
        if (alcance == null) return errAlcance!;

        var d = desde ?? DateTime.Today.AddDays(-30);
        var h = hasta ?? DateTime.Today;
        // Con alcance por sucursal, el filtro de sucursal es la suya (el SP igualmente solo devuelve lo de su alcance).
        var suc = alcance.FiSucursalId ?? sucursalId;
        var resp = await _montacargas.RegistroListarAsync(d, h, suc, montacargasId, tipo, UsuarioId, ct);
        if (ErrorDeLectura(resp) is { } err) return err;
        var vm = new MontacargasListaViewModel
        {
            Desde = d, Hasta = h, SucursalId = suc, MontacargasId = montacargasId, Tipo = tipo,
            VeTodos = alcance.FcNivel != "PROPIOS",
            Registros = resp.FbSucces ? resp.Datos : new(),
            Equipos = (await _montacargas.ListarAsync(alcance.FiSucursalId, soloActivos: true, ct)).Datos,
            Sucursales = SucursalesDelAlcance(await SucursalesModuloAsync(true, null, ct), alcance)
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
        // El SP valida el alcance con el usuario en sesión: fuera de alcance => 404 (NotFound), sin permiso => 403 (Forbid).
        var r = await _montacargas.RegistroObtenerAsync(id, UsuarioId, ct);
        if (ErrorDeLectura(r.Cabecera) is { } err) return err;
        if (!r.Cabecera.FbSucces || r.Registro == null)
        {
            TempData["Error"] = r.Cabecera.FcMensaje;
            return RedirectToAction(nameof(Index));
        }
        ViewData["Title"] = $"Registro de montacargas #{id}";
        return View(new MontacargasDetalleViewModel
        {
            Registro = r.Registro,
            Detalle = r.Detalle,
            Fotos = await _montacargas.FotosAsync(id, ct),
            Solicitud = await _montacargas.SolicitudPorRegistroAsync(id, UsuarioId, ct)
        });
    }

    /// <summary>Descarga/visualiza una foto o video del registro. Valida que el adjunto sea de MONTACARGAS y, con
    /// sp_montacargas_registro_acceso, que el usuario en sesión pueda ver ese registro. No abre adjuntos de tickets.</summary>
    [HttpGet]
    public async Task<IActionResult> Foto(int id, CancellationToken ct)
    {
        var (cab, adj, ruta) = await _montacargas.FotoParaDescargaAsync(id, UsuarioId, ct);
        if (cab.FiCodigo is 401 or 403) return Forbid();
        if (!cab.FbSucces || adj == null || ruta == null) return NotFound();
        return PhysicalFile(ruta, AdjuntoServicio.MimeDescarga(adj), adj.FcNombreOriginal);
    }

    // ================= Solicitudes (mig 155) =================

    [HttpGet]
    public async Task<IActionResult> Solicitudes(int? estadoId, int? sucursalId, int? montacargasId, DateTime? desde, DateTime? hasta, CancellationToken ct)
    {
        ViewData["Title"] = "Montacargas · solicitudes";
        var (alcance, errAlcance) = await ObtenerAlcanceAsync(ct);
        if (alcance == null) return errAlcance!;

        var suc = alcance.FiSucursalId ?? sucursalId;
        var resp = await _montacargas.SolicitudListarAsync(estadoId, suc, montacargasId, desde, hasta, UsuarioId, ct);
        if (ErrorDeLectura(resp) is { } err) return err;
        var vm = new MontacargasSolicitudesViewModel
        {
            EstadoId = estadoId, SucursalId = suc, MontacargasId = montacargasId, Desde = desde, Hasta = hasta,
            VeTodas = alcance.FcNivel != "PROPIOS",
            Solicitudes = resp.FbSucces ? resp.Datos : new(),
            Estados = await _montacargas.EstadosAsync(ct),
            Equipos = (await _montacargas.ListarAsync(alcance.FiSucursalId, soloActivos: false, ct)).Datos,
            Sucursales = SucursalesDelAlcance(await SucursalesModuloAsync(true, null, ct), alcance)
        };
        if (!resp.FbSucces) TempData["Error"] = resp.FcMensaje;
        return View(vm);
    }

    [HttpGet]
    public async Task<IActionResult> Solicitud(int id, CancellationToken ct)
    {
        var (alcance, errAlcance) = await ObtenerAlcanceAsync(ct);
        if (alcance == null) return errAlcance!;

        // El SP valida el alcance con el usuario en sesión: fuera de alcance => 404, sin permiso => 403.
        var r = await _montacargas.SolicitudObtenerAsync(id, UsuarioId, ct);
        if (ErrorDeLectura(r.Cabecera) is { } err) return err;
        if (!r.Cabecera.FbSucces || r.Solicitud == null)
        {
            TempData["Error"] = r.Cabecera.FcMensaje;
            return RedirectToAction(nameof(Solicitudes));
        }

        var reg = await _montacargas.RegistroObtenerAsync(r.Solicitud.FiRegistroId, UsuarioId, ct);
        var puedeRevisar = alcance.FbPuedeRevisar;
        var transiciones = new List<MontacargasEstadoModelo>();
        if (puedeRevisar)
        {
            var siguientes = MontacargasSolicitudEstados.Siguientes(r.Solicitud.FcEstadoCodigo);
            // Nadie aprueba su propia solicitud, salvo ADMIN y MONTACARGAS_ADMIN (fbAutoAprobar). El SP lo vuelve a validar.
            var esPropia = r.Solicitud.FiOperadorId == UsuarioId || r.Solicitud.FiCreadoPor == UsuarioId;
            if (esPropia && !alcance.FbAutoAprobar)
                siguientes = siguientes.Where(c => c != MontacargasSolicitudEstados.EnRevision).ToList();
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
    [RequierePermiso(Pantallas.MontacargasRevision, Pantallas.MontacargasGestion)]
    public async Task<IActionResult> SolicitudEstado(int id, string? estado, string? comentario, CancellationToken ct)
    {
        // El SP valida permiso, alcance por sucursal, transición y "no aprobar la propia".
        var resp = await _montacargas.SolicitudEstadoAsync(id, estado, comentario, UsuarioId, ct);
        if (resp.FiCodigo == 404) return NotFound();
        TempData[resp.FbSucces ? "Exito" : "Error"] = resp.FcMensaje;
        return RedirectToAction(nameof(Solicitud), new { id });
    }

    private async Task CargarPantallaAsync(MontacargasRegistroViewModel vm, CancellationToken ct)
    {
        vm.Equipos = (await _montacargas.ListarAsync(null, soloActivos: true, ct)).Datos;
        vm.Opciones = await _montacargas.OpcionesAsync(ct);
        vm.Sucursales = await SucursalesModuloAsync(false, null, ct);
        vm.OperadorNombre = NombreUsuario;
        ViewData["MaxMb"] = _tickets.MaxMbAdjunto;
        ViewData["MaxCount"] = _tickets.MaxAdjuntosPorSubida;
    }

    // ================= Usuarios del módulo (mig 157) =================
    // Solo operadores (MONTACARGAS) y encargados (MONTACARGAS_REVISOR). Los SP validan permiso, rol actual del usuario y roles
    // asignables en la BD. La contraseña nunca vuelve en una respuesta ni en una vista.

    /// <summary>Misma convención que SeguridadController: modal => Json(resp); si no, TempData + redirect.</summary>
    private IActionResult RespuestaUsuarios(RespuestaSp resp, string redirectAction, object? routeValues = null)
    {
        if (Request.EsModal()) return Json(resp);
        TempData[resp.FbSucces ? "Exito" : "Error"] = resp.FcMensaje;
        return RedirectToAction(redirectAction, routeValues);
    }

    [HttpGet]
    [RequierePermiso(Pantallas.MontacargasUsuarios)]
    public async Task<IActionResult> Usuarios(CancellationToken ct)
    {
        ViewData["Title"] = "Montacargas · usuarios";
        var r = await _montacargas.UsuariosListarAsync(UsuarioId, ct);
        if (r.FiCodigo is 401 or 403) return Forbid();
        if (!r.FbSucces) TempData["Error"] = r.FcMensaje;
        return View(r.FbSucces ? r.Datos : new List<FM.OrigenDatos.Modelos.Seguridad.UsuarioModelo>());
    }

    [HttpGet]
    [RequierePermiso(Pantallas.MontacargasUsuarios)]
    public async Task<IActionResult> Usuario(int? id, CancellationToken ct)
    {
        var roles = await _montacargas.UsuarioRolesAsync(UsuarioId, ct);
        if (roles.FiCodigo is 401 or 403) return Forbid();
        var vm = new MontacargasUsuarioViewModel
        {
            Roles = roles.FbSucces ? roles.Datos : new()
        };
        if (id is > 0)
        {
            var r = await _montacargas.UsuarioObtenerAsync(id.Value, UsuarioId, ct);
            if (ErrorDeLectura(r) is { } err) return err;
            if (!r.FbSucces || r.Datos.FirstOrDefault() is not { } u)
            {
                TempData["Error"] = r.FcMensaje;
                return RedirectToAction(nameof(Usuarios));
            }
            vm.FiId = u.FiId;
            vm.FcUsuario = u.FcUsuario;
            vm.FcActiveDirectory = u.FcActiveDirectory;
            vm.FcNombre = u.FcNombre;
            vm.FcCorreo = u.FcCorreo;
            vm.FcTelefono = u.FcTelefono;
            vm.FiRolId = u.FiRolId;
            vm.FiSucursalId = u.FiSucursalId;
        }
        vm.Sucursales = await SucursalesModuloAsync(false, vm.FiSucursalId, ct);
        ViewData["Title"] = id is > 0 ? "Editar usuario" : "Nuevo usuario";
        return Request.EsModal() ? PartialView("_FormularioUsuario", vm) : View("Usuario", vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasUsuarios)]
    public async Task<IActionResult> GuardarUsuario(MontacargasUsuarioViewModel vm, CancellationToken ct)
    {
        var resp = await _montacargas.UsuarioGuardarAsync(vm.FiId, vm.FcUsuario, vm.FcActiveDirectory, vm.FcNombre, vm.FcCorreo,
            vm.FcTelefono, vm.FiRolId, vm.FiSucursalId, vm.ContrasenaNueva, Ip, UsuarioId, ct);
        if (!resp.FbSucces && !Request.EsModal())
        {
            TempData["Error"] = resp.FcMensaje;
            return RedirectToAction(nameof(Usuario), new { id = vm.FiId });
        }
        return RespuestaUsuarios(resp, nameof(Usuarios));
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasUsuarios)]
    public async Task<IActionResult> ActivarUsuario(int id, bool activo, CancellationToken ct)
    {
        var resp = await _montacargas.UsuarioActivarAsync(id, activo, Ip, UsuarioId, ct);
        return RespuestaUsuarios(resp, nameof(Usuarios));
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasUsuarios)]
    public async Task<IActionResult> RestablecerClave(int id, CancellationToken ct)
    {
        var resp = await _montacargas.UsuarioRestablecerClaveAsync(id, Ip, UsuarioId, ct);
        return RespuestaUsuarios(resp, nameof(Usuarios));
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
        var combosEq = (await _catalogos.ObtenerCombosAsync(ct)).Combos;
        combosEq.Sucursales = await SucursalesModuloAsync(false, null, ct);
        ViewBag.Combos = combosEq;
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
        var combosEq = (await _catalogos.ObtenerCombosAsync(ct)).Combos;
        combosEq.Sucursales = await SucursalesModuloAsync(false, m.FiSucursalId, ct);
        ViewBag.Combos = combosEq;
        var vm = new MontacargasEquipoViewModel
        {
            FiId = m.FiId, FcCodigo = m.FcCodigo, FcNombre = m.FcNombre, FiSucursalId = m.FiSucursalId,
            FiUbicacionId = m.FiUbicacionId, FiActivoId = m.FiActivoId, FcMarca = m.FcMarca, FcModelo = m.FcModelo,
            FnHorometro = m.FnHorometro, FcBodega = m.FcBodega, FcCombustible = m.FcCombustible
        };
        return Request.EsModal() ? PartialView("_FormularioEquipo", vm) : View("FormularioEquipo", vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> GuardarEquipo(MontacargasEquipoViewModel vm, CancellationToken ct)
    {
        var resp = await _montacargas.GuardarAsync(vm.FiId, vm.FcCodigo, vm.FcNombre, vm.FiSucursalId, vm.FiUbicacionId,
            vm.FiActivoId, vm.FcMarca, vm.FcModelo, vm.FnHorometro, vm.FcBodega, vm.FcCombustible, UsuarioId, ct);
        if (Request.EsModal()) return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
        TempData[resp.FbSucces ? "Exito" : "Error"] = resp.FcMensaje;
        return RedirectToAction(nameof(Equipos));
    }

    // ================= Sucursales del módulo (mig 164-165) =================

    [HttpGet]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> Sucursales(CancellationToken ct)
    {
        ViewData["Title"] = "Montacargas · sucursales";
        var r = await _montacargas.SucursalesAdminAsync(ct);
        if (!r.Cabecera.FbSucces) TempData["Error"] = r.Cabecera.FcMensaje;
        return View(r);
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> GuardarSucursal(int fiSucursalId, string? fcNombre, int fiOrden, bool fbActivo, CancellationToken ct)
    {
        var resp = await _montacargas.SucursalGuardarAsync(fiSucursalId, fcNombre, fiOrden, fbActivo, UsuarioId, ct);
        TempData[resp.FbSucces ? "Exito" : "Error"] = resp.FcMensaje;
        return RedirectToAction(nameof(Sucursales));
    }

    [HttpPost, ValidateAntiForgeryToken]
    [RequierePermiso(Pantallas.MontacargasGestion)]
    public async Task<IActionResult> ActivarEquipo(int id, bool activo, CancellationToken ct)
    {
        var resp = await _montacargas.ActivarAsync(id, activo, UsuarioId, ct);
        return Json(new { resp.FiCodigo, resp.FcMensaje, resp.FbSucces, resp.FjData });
    }
}
