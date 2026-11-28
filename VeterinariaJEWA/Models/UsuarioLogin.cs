namespace JEWA.Web.Models;

/// Columnas que devuelve seguridad.usp_Usuario_Login (mismos nombres).
public class UsuarioLogin
{
    public int UsuarioId { get; set; }
    public string NombreUsuario { get; set; } = "";
    public string Correo { get; set; } = "";
    public string ContrasenaHash { get; set; } = "";
    public int RolId { get; set; }
    public string Rol { get; set; } = "";
}