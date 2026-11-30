namespace FM.OrigenDatos.Modelos.Seguridad;

/// <summary>Biométrico (WebAuthn) de un usuario. Solo llave pública.</summary>
public class UsuarioCredencialModelo
{
    public int FiId { get; set; }
    public int FiUsuarioId { get; set; }
    public string FcCredencialId { get; set; } = "";
    public string FcLlavePublica { get; set; } = "";
    public long FiContadorFirmas { get; set; }
    public string FcNombreDispositivo { get; set; } = "";
    public string? FcTransportes { get; set; }
    public DateTime? FdUltimoUso { get; set; }
    public DateTime FdCreado { get; set; }
}

public class WebAuthnResumenModelo
{
    public int FiMaximo { get; set; }
    public bool FbPuedeRegistrar { get; set; }
}
