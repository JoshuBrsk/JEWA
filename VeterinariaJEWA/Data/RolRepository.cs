using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

public class RolRepository
{
    private readonly ConexionDb _db;

    public RolRepository(ConexionDb db) => _db = db;

    public async Task<List<Rol>> ListarAsync()
    {
        using var cn = _db.Crear();
        using var cmd = new SqlCommand("seguridad.usp_Rol_Listar", cn)
        {
            CommandType = CommandType.StoredProcedure
        };

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<Rol>();
        while (await rd.ReadAsync())
        {
            lista.Add(new Rol
            {
                RolId  = rd.GetInt32(rd.GetOrdinal("RolId")),
                Nombre = rd.GetString(rd.GetOrdinal("Nombre"))
            });
        }

        return lista;
    }
}
