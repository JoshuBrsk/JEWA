using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

public class MascotaRepository
{
    private readonly ConexionDb _db;

    public MascotaRepository(ConexionDb db) => _db = db;

    /// <summary>Busca por nombre de la mascota, dueño, raza o especie. clienteId limita a un cliente.</summary>
    public async Task<List<Mascota>> BuscarAsync(string? texto, bool soloActivos, int? clienteId = null)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Mascota_Buscar");
        cmd.Parameters.Add("@Texto", SqlDbType.NVarChar, 200).Value = (object?)texto ?? DBNull.Value;
        cmd.Parameters.Add("@SoloActivos", SqlDbType.Bit).Value = soloActivos;
        cmd.Parameters.Add("@ClienteId", SqlDbType.Int).Value = (object?)clienteId ?? DBNull.Value;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<Mascota>();
        while (await rd.ReadAsync())
            lista.Add(Mapear(rd));

        return lista;
    }

    public async Task<Mascota?> ObtenerPorIdAsync(int mascotaId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Mascota_ObtenerPorId");
        cmd.Parameters.Add("@MascotaId", SqlDbType.Int).Value = mascotaId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        return await rd.ReadAsync() ? Mapear(rd) : null;
    }

    /// <summary>Devuelve el Id de la mascota creada. Lanza SqlException 50001 a 50003 si no pasa las validaciones.</summary>
    public async Task<int> CrearAsync(int clienteId, int razaId, string nombre, string sexo,
                                      DateTime? fechaNacimiento, int? ejecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Mascota_Crear");
        cmd.Parameters.Add("@ClienteId", SqlDbType.Int).Value = clienteId;
        cmd.Parameters.Add("@RazaId", SqlDbType.Int).Value = razaId;
        AgregarDatos(cmd, nombre, sexo, fechaNacimiento);
        AgregarEjecutor(cmd, ejecutorId);

        await cn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task ActualizarAsync(int mascotaId, int razaId, string nombre, string sexo,
                                      DateTime? fechaNacimiento, int? ejecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Mascota_Actualizar");
        cmd.Parameters.Add("@MascotaId", SqlDbType.Int).Value = mascotaId;
        cmd.Parameters.Add("@RazaId", SqlDbType.Int).Value = razaId;
        AgregarDatos(cmd, nombre, sexo, fechaNacimiento);
        AgregarEjecutor(cmd, ejecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task CambiarEstadoAsync(int mascotaId, bool activo, int? ejecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Mascota_CambiarEstado");
        cmd.Parameters.Add("@MascotaId", SqlDbType.Int).Value = mascotaId;
        cmd.Parameters.Add("@Activo", SqlDbType.Bit).Value = activo;
        AgregarEjecutor(cmd, ejecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // ---------- Apoyo ----------

    private static SqlCommand Procedimiento(SqlConnection cn, string nombre) =>
        new(nombre, cn) { CommandType = CommandType.StoredProcedure };

    // Tamaños iguales a los de los SP (más anchos que la columna: el SP valida el largo)
    private static void AgregarDatos(SqlCommand cmd, string nombre, string sexo, DateTime? fechaNacimiento)
    {
        cmd.Parameters.Add("@Nombre", SqlDbType.NVarChar, 100).Value = nombre;
        cmd.Parameters.Add("@Sexo", SqlDbType.NVarChar, 10).Value = sexo;
        cmd.Parameters.Add("@FechaNacimiento", SqlDbType.Date).Value = (object?)fechaNacimiento ?? DBNull.Value;
    }

    private static void AgregarEjecutor(SqlCommand cmd, int? ejecutorId) =>
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = (object?)ejecutorId ?? DBNull.Value;

    private static Mascota Mapear(SqlDataReader rd)
    {
        var iFecha = rd.GetOrdinal("FechaNacimiento");

        return new Mascota
        {
            MascotaId       = rd.GetInt32(rd.GetOrdinal("MascotaId")),
            ClienteId       = rd.GetInt32(rd.GetOrdinal("ClienteId")),
            Cliente         = rd.GetString(rd.GetOrdinal("Cliente")),
            RazaId          = rd.GetInt32(rd.GetOrdinal("RazaId")),
            Raza            = rd.GetString(rd.GetOrdinal("Raza")),
            EspecieId       = rd.GetInt32(rd.GetOrdinal("EspecieId")),
            Especie         = rd.GetString(rd.GetOrdinal("Especie")),
            Nombre          = rd.GetString(rd.GetOrdinal("Nombre")),
            Sexo            = rd.GetString(rd.GetOrdinal("Sexo")),
            FechaNacimiento = rd.IsDBNull(iFecha) ? null : rd.GetDateTime(iFecha),
            Activo          = rd.GetBoolean(rd.GetOrdinal("Activo"))
        };
    }
}
