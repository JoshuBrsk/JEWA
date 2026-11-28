namespace JEWA.Web.Models;

/// <summary>Fila de seguridad.usp_Usuario_Listar / usp_Usuario_ObtenerPorId (sin el hash).</summary>
public class Usuario
{
    public int UsuarioId { get; set; }
    public string NombreUsuario { get; set; } = "";
    public string Correo { get; set; } = "";
    public int RolId { get; set; }
    public string Rol { get; set; } = "";
    public bool Activo { get; set; }
}

/// <summary>Fila de seguridad.usp_Rol_Listar.</summary>
public class Rol
{
    public int RolId { get; set; }
    public string Nombre { get; set; } = "";
}
