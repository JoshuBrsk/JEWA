using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

/// <summary>Catálogos para los desplegables (especies y razas).</summary>
public class CatalogoRepository
{
    private readonly ConexionDb _db;

    public CatalogoRepository(ConexionDb db) => _db = db;

    public async Task<List<Especie>> ListarEspeciesAsync()
    {
        using var cn = _db.Crear();
        using var cmd = new SqlCommand("catalogo.usp_Especie_Listar", cn)
        {
            CommandType = CommandType.StoredProcedure
        };

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<Especie>();
        while (await rd.ReadAsync())
        {
            lista.Add(new Especie
            {
                EspecieId = rd.GetInt32(rd.GetOrdinal("EspecieId")),
                Nombre    = rd.GetString(rd.GetOrdinal("Nombre"))
            });
        }

        return lista;
    }

    /// <summary>Sin especieId devuelve todas las razas.</summary>
    public async Task<List<Raza>> ListarRazasAsync(int? especieId = null)
    {
        using var cn = _db.Crear();
        using var cmd = new SqlCommand("catalogo.usp_Raza_Listar", cn)
        {
            CommandType = CommandType.StoredProcedure
        };
        cmd.Parameters.Add("@EspecieId", SqlDbType.Int).Value = (object?)especieId ?? DBNull.Value;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<Raza>();
        while (await rd.ReadAsync())
        {
            lista.Add(new Raza
            {
                RazaId    = rd.GetInt32(rd.GetOrdinal("RazaId")),
                EspecieId = rd.GetInt32(rd.GetOrdinal("EspecieId")),
                Nombre    = rd.GetString(rd.GetOrdinal("Nombre"))
            });
        }

        return lista;
    }
}
