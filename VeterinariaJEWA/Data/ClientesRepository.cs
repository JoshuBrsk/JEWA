using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

public class ClienteRepository
{
    private readonly ConexionDb _db;

    public ClienteRepository(ConexionDb db) => _db = db;

    public async Task<List<Cliente>> BuscarAsync(string? texto, bool soloActivos)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cliente_Buscar");
        cmd.Parameters.Add("@Texto", SqlDbType.NVarChar, 100).Value = (object?)texto ?? DBNull.Value;
        cmd.Parameters.Add("@SoloActivos", SqlDbType.Bit).Value = soloActivos;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<Cliente>();
        while (await rd.ReadAsync())
            lista.Add(Mapear(rd));

        return lista;
    }

    public async Task<Cliente?> ObtenerPorIdAsync(int clienteId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cliente_ObtenerPorId");
        cmd.Parameters.Add("@ClienteId", SqlDbType.Int).Value = clienteId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        return await rd.ReadAsync() ? Mapear(rd) : null;
    }

    /// Devuelve el Id del cliente creado. Lanza SqlException (50001 a 50003) si no pasa las validaciones.
    public async Task<int> CrearAsync(Cliente cliente, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cliente_Crear");
        AgregarDatos(cmd, cliente);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = (object?)usuarioEjecutorId ?? DBNull.Value;

        await cn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task ActualizarAsync(Cliente cliente, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cliente_Actualizar");
        cmd.Parameters.Add("@ClienteId", SqlDbType.Int).Value = cliente.ClienteId;
        AgregarDatos(cmd, cliente);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = (object?)usuarioEjecutorId ?? DBNull.Value;

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task CambiarEstadoAsync(int clienteId, bool activo, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cliente_CambiarEstado");
        cmd.Parameters.Add("@ClienteId", SqlDbType.Int).Value = clienteId;
        cmd.Parameters.Add("@Activo", SqlDbType.Bit).Value = activo;
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = (object?)usuarioEjecutorId ?? DBNull.Value;

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // ---------- Apoyo ----------

    private static SqlCommand Procedimiento(SqlConnection cn, string nombre) =>
        new(nombre, cn) { CommandType = CommandType.StoredProcedure };

    private static void AgregarDatos(SqlCommand cmd, Cliente c)
    {
        cmd.Parameters.Add("@Nombre", SqlDbType.NVarChar, 100).Value = c.Nombre;
        cmd.Parameters.Add("@Apellido", SqlDbType.NVarChar, 100).Value = c.Apellido;
        cmd.Parameters.Add("@Telefono", SqlDbType.NVarChar, 20).Value = c.Telefono;
        cmd.Parameters.Add("@Correo", SqlDbType.NVarChar, 100).Value = (object?)c.Correo ?? DBNull.Value;
        cmd.Parameters.Add("@Direccion", SqlDbType.NVarChar, 200).Value = (object?)c.Direccion ?? DBNull.Value;
    }

    private static Cliente Mapear(SqlDataReader rd) => new()
    {
        ClienteId = rd.GetInt32(rd.GetOrdinal("ClienteId")),
        Nombre = rd.GetString(rd.GetOrdinal("Nombre")),
        Apellido = rd.GetString(rd.GetOrdinal("Apellido")),
        Telefono = rd.GetString(rd.GetOrdinal("Telefono")),
        Correo = TextoONulo(rd, "Correo"),
        Direccion = TextoONulo(rd, "Direccion"),
        Activo = rd.GetBoolean(rd.GetOrdinal("Activo"))
    };

    private static string? TextoONulo(SqlDataReader rd, string columna)
    {
        var i = rd.GetOrdinal(columna);
        return rd.IsDBNull(i) ? null : rd.GetString(i);
    }
}
