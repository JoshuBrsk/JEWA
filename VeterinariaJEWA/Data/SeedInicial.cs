using System.Data;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

/// Si la base no tiene ningún usuario, crea el administrador inicial.
/// Requiere haber ejecutado Veterinaria_JEWA_Datos_Iniciales.sql (roles).
/// Cambia la contraseña después de entrar por primera vez.
public class SeedInicial
{
    private const string UsuarioAdmin = "admin";
    private const string CorreoAdmin = "admin@jewa.com";
    private const string ContrasenaAdmin = "Admin123!";

    private readonly ConexionDb _db;

    public SeedInicial(ConexionDb db) => _db = db;

    public void Ejecutar()
    {
        using var cn = _db.Crear();
        cn.Open();

        // 1. Si ya hay usuarios, no hace nada
        using (var cmd = new SqlCommand("SELECT COUNT(*) FROM seguridad.Usuario", cn))
        {
            if ((int)cmd.ExecuteScalar()! > 0) return;
        }

        // 2. Busca el rol Administrador
        int rolId;
        using (var cmd = new SqlCommand("SELECT RolId FROM seguridad.Rol WHERE Nombre = @Nombre", cn))
        {
            cmd.Parameters.Add("@Nombre", SqlDbType.NVarChar, 50).Value = "Administrador";
            var resultado = cmd.ExecuteScalar();

            if (resultado is null)
                throw new InvalidOperationException(
                    "No existe el rol 'Administrador'. Ejecuta primero Veterinaria_JEWA_Datos_Iniciales.sql");

            rolId = (int)resultado;
        }

        // 3. Crea el usuario con el SP (el hash lo genera BCrypt)
        using (var cmd = new SqlCommand("seguridad.usp_Usuario_Crear", cn)
        {
            CommandType = CommandType.StoredProcedure
        })
        {
            cmd.Parameters.Add("@RolId", SqlDbType.Int).Value = rolId;
            cmd.Parameters.Add("@NombreUsuario", SqlDbType.NVarChar, 50).Value = UsuarioAdmin;
            cmd.Parameters.Add("@Correo", SqlDbType.NVarChar, 100).Value = CorreoAdmin;
            cmd.Parameters.Add("@ContrasenaHash", SqlDbType.NVarChar, 255).Value =
                BCrypt.Net.BCrypt.HashPassword(ContrasenaAdmin);

            cmd.ExecuteScalar();
        }
    }
}