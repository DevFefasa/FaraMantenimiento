namespace FM.OrigenDatos.Modelos.Correo;

/// <summary>Modo de envío de correos (tabla correoconfiguracion).</summary>
public class CorreoConfiguracionModelo
{
    public string FcModo { get; set; } = "PRUEBA";
    public string FcCorreoPruebas { get; set; } = "";
    public DateTime? FdModificado { get; set; }
    public string? FcModificadoPor { get; set; }
}
