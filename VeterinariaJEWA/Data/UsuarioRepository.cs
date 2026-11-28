using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

public class UsuarioRepository
{
    private readonly ConexionDb _db;

    public UsuarioRepository(ConexionDb db) => _db = db;

    // ---------- Login ----------

    /// 
    /// Devuelve el usuario activo con su hash, o null si no existe o está inactivo.
    /// La contraseña se verifica en el controlador con BCrypt.
    ///
    public async Task<UsuarioLogin?> ObtenerParaLoginAsync(string nombreUsuario)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "seguridad.usp_Usuario_Login");
        cmd.Parameters.Add("@NombreUsuario", SqlDbType.NVarChar, 100).Value = nombreUsuario;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        if (!await rd.ReadAsync()) return null;

        return new UsuarioLogin
        {
            UsuarioId = rd.GetInt32(rd.GetOrdinal("UsuarioId")),
            NombreUsuario = rd.GetString(rd.GetOrdinal("NombreUsuario")),
            Correo = rd.GetString(rd.GetOrdinal("Correo")),
            ContrasenaHash = rd.GetString(rd.GetOrdinal("ContrasenaHash")),
            RolId = rd.GetInt32(rd.GetOrdinal("RolId")),
            Rol = rd.GetString(rd.GetOrdinal("Rol"))
        };
    }

    // ---------- Administración ----------

    public async Task<List<Usuario>> ListarAsync(bool soloActivos)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "seguridad.usp_Usuario_Listar");
        cmd.Parameters.Add("@SoloActivos", SqlDbType.Bit).Value = soloActivos;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<Usuario>();
        while (await rd.ReadAsync())
            lista.Add(Mapear(rd));

        return lista;
    }

    public async Task<Usuario?> ObtenerPorIdAsync(int usuarioId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "seguridad.usp_Usuario_ObtenerPorId");
        cmd.Parameters.Add("@UsuarioId", SqlDbType.Int).Value = usuarioId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        return await rd.ReadAsync() ? Mapear(rd) : null;
    }

    /// Devuelve el Id del usuario creado. Lanza SqlException 50001 a 50003 si no pasa las validaciones
    public async Task<int> CrearAsync(int rolId, string nombreUsuario, string correo,
                                      string contrasenaHash, int? ejecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "seguridad.usp_Usuario_Crear");
        cmd.Parameters.Add("@RolId", SqlDbType.Int).Value = rolId;
        cmd.Parameters.Add("@NombreUsuario", SqlDbType.NVarChar, 100).Value = nombreUsuario;
        cmd.Parameters.Add("@Correo", SqlDbType.NVarChar, 200).Value = correo;
        cmd.Parameters.Add("@ContrasenaHash", SqlDbType.NVarChar, 500).Value = contrasenaHash;
        AgregarEjecutor(cmd, ejecutorId);

        await cn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task ActualizarAsync(int usuarioId, int rolId, string correo, int? ejecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "seguridad.usp_Usuario_Actualizar");
        cmd.Parameters.Add("@UsuarioId", SqlDbType.Int).Value = usuarioId;
        cmd.Parameters.Add("@RolId", SqlDbType.Int).Value = rolId;
        cmd.Parameters.Add("@Correo", SqlDbType.NVarChar, 200).Value = correo;
        AgregarEjecutor(cmd, ejecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task CambiarContrasenaAsync(int usuarioId, string contrasenaHash, int? ejecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "seguridad.usp_Usuario_CambiarContrasena");
        cmd.Parameters.Add("@UsuarioId", SqlDbType.Int).Value = usuarioId;
        cmd.Parameters.Add("@ContrasenaHash", SqlDbType.NVarChar, 500).Value = contrasenaHash;
        AgregarEjecutor(cmd, ejecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task CambiarEstadoAsync(int usuarioId, bool activo, int? ejecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "seguridad.usp_Usuario_CambiarEstado");
        cmd.Parameters.Add("@UsuarioId", SqlDbType.Int).Value = usuarioId;
        cmd.Parameters.Add("@Activo", SqlDbType.Bit).Value = activo;
        AgregarEjecutor(cmd, ejecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // ---------- Apoyo ----------

    private static SqlCommand Procedimiento(SqlConnection cn, string nombre) =>
        new(nombre, cn) { CommandType = CommandType.StoredProcedure };

    private static void AgregarEjecutor(SqlCommand cmd, int? ejecutorId) =>
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = (object?)ejecutorId ?? DBNull.Value;

    private static Usuario Mapear(SqlDataReader rd) => new()
    {
        UsuarioId = rd.GetInt32(rd.GetOrdinal("UsuarioId")),
        NombreUsuario = rd.GetString(rd.GetOrdinal("NombreUsuario")),
        Correo = rd.GetString(rd.GetOrdinal("Correo")),
        RolId = rd.GetInt32(rd.GetOrdinal("RolId")),
        Rol = rd.GetString(rd.GetOrdinal("Rol")),
        Activo = rd.GetBoolean(rd.GetOrdinal("Activo"))
    };
}