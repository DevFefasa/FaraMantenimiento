using System.ComponentModel.DataAnnotations;

namespace FaraMantenimiento.ViewModels.Tickets;

public class TicketCrearViewModel
{
    [Required(ErrorMessage = "La sucursal es obligatoria")]
    [Display(Name = "Sucursal")]
    public int FiSucursalId { get; set; }

    [Display(Name = "Edificio")]
    public int? FiEdificioId { get; set; }

    [Display(Name = "Ubicación")]
    public int? FiUbicacionId { get; set; }

    [Display(Name = "Detalle de ubicación")]
    [StringLength(250)]
    public string? FcUbicacionDetalle { get; set; }

    [Display(Name = "Activo")]
    public int? FiActivoId { get; set; }

    // Mig 170: lo que el solicitante sabe decir (techo, piso, iluminación...).
    [Display(Name = "¿Qué tiene el problema?")]
    public int? FiElementoId { get; set; }

    // Categoría opcional; prioridad y tipo los fija Mantenimiento / el SP (CORRECTIVO).
    [Display(Name = "Categoría")]
    public int? FiCategoriaId { get; set; }

    [Required(ErrorMessage = "La descripción es obligatoria")]
    [Display(Name = "Descripción")]
    public string FcDescripcion { get; set; } = "";
}

public class TicketListaViewModel
{
    public string Titulo { get; set; } = "Tickets";
    public string Modo { get; set; } = "todos";
    public FM.Programacion.Servicios.Tickets.TicketFiltro Filtro { get; set; } = new();
    public IReadOnlyList<FM.OrigenDatos.Modelos.Tickets.TicketListaModelo> Items { get; set; } = Array.Empty<FM.OrigenDatos.Modelos.Tickets.TicketListaModelo>();
    public string? FjData { get; set; }
    public FM.OrigenDatos.Modelos.Catalogos.CatalogoCombosModelo? Combos { get; set; }
    /// <summary>Pestañas disponibles con abiertos por pestaña (sp_ticket_vistas_resumen).</summary>
    public List<FM.OrigenDatos.Modelos.Tickets.TicketVistaResumenModelo> Vistas { get; set; } = new();
}

public class TicketDetalleViewModel
{
    public FM.OrigenDatos.Modelos.Tickets.TicketDetalleModelo Ticket { get; set; } = new();
    public List<FM.OrigenDatos.Modelos.Tickets.TicketEstadoHistorialModelo> Historial { get; set; } = new();
    public List<FM.OrigenDatos.Modelos.Tickets.TicketMaterialModelo> Materiales { get; set; } = new();
    public FM.OrigenDatos.Modelos.Tickets.TicketEncuestaModelo? Encuesta { get; set; }
    public List<FM.OrigenDatos.Modelos.Tickets.TicketComentarioModelo> Comentarios { get; set; } = new();
    public List<FM.OrigenDatos.Modelos.Tickets.TicketPresupuestoModelo> Presupuestos { get; set; } = new();
    public List<FM.OrigenDatos.Modelos.Tickets.TicketPresupuestoPasoModelo> PresupuestoPasos { get; set; } = new();
    public FM.Programacion.Servicios.Tickets.TicketAccionesDisponibles Acciones { get; set; } = new();
    public FM.OrigenDatos.Modelos.Catalogos.CatalogoCombosModelo? Combos { get; set; }
    public List<FM.OrigenDatos.Modelos.Adjunto.AdjuntoModelo> Adjuntos { get; set; } = new();
    // Mig 133: catálogos de los modales de evaluar (rechazo y clasificación).
    public List<FM.OrigenDatos.Modelos.Catalogos.CatalogoDescripcionModelo> MotivosRechazo { get; set; } = new();
    public List<FM.OrigenDatos.Modelos.Catalogos.CatalogoDescripcionModelo> CategoriasContables { get; set; } = new();
}

/// <summary>
/// Página de confirmación al abrir el enlace del correo de presupuesto (mig 140).
/// Callers: TicketsController.ConfirmarPresupuesto. Views: ConfirmarPresupuesto.cshtml.
/// User: "muestra una página de confirmación (no aprueba con un GET)".
/// </summary>
public class ConfirmarPresupuestoViewModel
{
    public string Token { get; set; } = "";
    public FM.OrigenDatos.Conexion.RespuestaSp Cabecera { get; set; } = new();
    public FM.OrigenDatos.Modelos.Tickets.PresupuestoTokenModelo? Datos { get; set; }
    public string? Comentario { get; set; }
}
