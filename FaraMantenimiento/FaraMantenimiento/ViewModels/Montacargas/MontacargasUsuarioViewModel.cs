using FM.OrigenDatos.Modelos.Catalogos;
using FM.OrigenDatos.Modelos.Seguridad;

namespace FaraMantenimiento.ViewModels.Montacargas;

// Callers: MontacargasController (Usuario GET / GuardarUsuario POST) + Views/Montacargas/Usuario.cshtml, _FormularioUsuario.cshtml
// Mig 157: usuarios del módulo (operador MONTACARGAS o encargado MONTACARGAS_REVISOR). Sucursal obligatoria.

/// <summary>Formulario de usuario de montacargas. ContrasenaNueva solo se usa al crear (opcional si hay correo: se genera y se envía).</summary>
public class MontacargasUsuarioViewModel
{
    public int? FiId { get; set; }
    public string? FcUsuario { get; set; }
    public string? FcActiveDirectory { get; set; }
    public string? FcNombre { get; set; }
    public string? FcCorreo { get; set; }
    public string? FcTelefono { get; set; }
    public int FiRolId { get; set; }
    public int? FiSucursalId { get; set; }
    /// <summary>Solo al crear. Nunca se rellena al mostrar el formulario.</summary>
    public string? ContrasenaNueva { get; set; }

    // Datos de pantalla (no se envían)
    /// <summary>Solo MONTACARGAS y MONTACARGAS_REVISOR (sp_montacargas_usuario_roles).</summary>
    public List<RolModelo> Roles { get; set; } = new();
    public List<CatalogoItemModelo> Sucursales { get; set; } = new();
}
