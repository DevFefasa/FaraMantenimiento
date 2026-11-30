using FM.OrigenDatos.Conexion;
using FM.OrigenDatos.Modelos.Seguridad;

namespace FM.OrigenDatos.Repositorios;

public class WebAuthnRepositorio
{
    private readonly IEjecutorSp _sp;

    public WebAuthnRepositorio(IEjecutorSp sp) => _sp = sp;

    public Task<(RespuestaSp Cabecera, List<UsuarioCredencialModelo> Credenciales, List<WebAuthnResumenModelo> Resumen)> ListarAsync(
        int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarDosAsync<UsuarioCredencialModelo, WebAuthnResumenModelo>("sp_webauthn_listar", new { p_fiUsuarioId = fiUsuarioId }, ct);

    public Task<RespuestaSp> GuardarAsync(
        string fcCredencialId, string fcLlavePublica, long fiContadorFirmas, string fcNombreDispositivo, string? fcTransportes,
        int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_webauthn_guardar", new
        {
            p_fcCredencialId = fcCredencialId,
            p_fcLlavePublica = fcLlavePublica,
            p_fiContadorFirmas = fiContadorFirmas,
            p_fcNombreDispositivo = fcNombreDispositivo,
            p_fcTransportes = fcTransportes,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public Task<RespuestaSp<UsuarioCredencialModelo>> ObtenerAsync(string fcCredencialId, CancellationToken ct = default) =>
        _sp.EjecutarAsync<UsuarioCredencialModelo>("sp_webauthn_obtener", new { p_fcCredencialId = fcCredencialId }, ct);

    public Task<RespuestaSp> UsarAsync(int fiId, long fiContadorFirmas, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_webauthn_usar", new
        {
            p_fiId = fiId,
            p_fiContadorFirmas = fiContadorFirmas,
            p_fiUsuarioId = fiUsuarioId
        }, ct);

    public Task<RespuestaSp> DesactivarAsync(int fiId, int fiUsuarioId, CancellationToken ct = default) =>
        _sp.EjecutarAsync("sp_webauthn_desactivar", new { p_fiId = fiId, p_fiUsuarioId = fiUsuarioId }, ct);
}
