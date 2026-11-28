// Data/CitaRepository.cs
using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

public class CitaRepository
{
    private readonly ConexionDb _db;

    public CitaRepository(ConexionDb db) => _db = db;

    public async Task<List<CitaItem>> BuscarAsync(string? texto, DateTime? desde, DateTime? hasta, string? estado)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cita_Buscar");
        cmd.Parameters.Add("@Texto", SqlDbType.NVarChar, 200).Value = Db(texto);
        cmd.Parameters.Add("@Desde", SqlDbType.Date).Value = Db(desde?.Date);
        cmd.Parameters.Add("@Hasta", SqlDbType.Date).Value = Db(hasta?.Date);
        cmd.Parameters.Add("@Estado", SqlDbType.NVarChar, 50).Value = Db(estado);

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<CitaItem>();
        while (await rd.ReadAsync())
            lista.Add(Mapear(rd));
        return lista;
    }

    public async Task<CitaItem?> ObtenerPorIdAsync(int citaId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cita_ObtenerPorId");
        cmd.Parameters.Add("@CitaId", SqlDbType.Int).Value = citaId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();
        return await rd.ReadAsync() ? Mapear(rd) : null;
    }

    /// Devuelve el Id de la cita creada.
    public async Task<int> CrearAsync(CitaFormViewModel m, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cita_Crear");
        cmd.Parameters.Add("@MascotaId", SqlDbType.Int).Value = m.MascotaId;
        AgregarDatos(cmd, m);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task ActualizarAsync(CitaFormViewModel m, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cita_Actualizar");
        cmd.Parameters.Add("@CitaId", SqlDbType.Int).Value = m.CitaId;
        AgregarDatos(cmd, m);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task CambiarEstadoAsync(int citaId, bool cancelar, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Cita_CambiarEstado");
        cmd.Parameters.Add("@CitaId", SqlDbType.Int).Value = citaId;
        cmd.Parameters.Add("@Cancelar", SqlDbType.Bit).Value = cancelar;
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task<List<TipoCitaOpcion>> ListarTiposAsync()
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "catalogo.usp_TipoCita_Listar");

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<TipoCitaOpcion>();
        while (await rd.ReadAsync())
            lista.Add(new TipoCitaOpcion
            {
                TipoCitaId = rd.GetInt32(rd.GetOrdinal("TipoCitaId")),
                Nombre = rd.GetString(rd.GetOrdinal("Nombre"))
            });
        return lista;
    }

    // ---------------- Apoyo interno ----------------

    private static SqlCommand Procedimiento(SqlConnection cn, string nombre) =>
        new(nombre, cn) { CommandType = CommandType.StoredProcedure };

    private static object Db(object? valor) => valor ?? DBNull.Value;

    private static void AgregarDatos(SqlCommand cmd, CitaFormViewModel m)
    {
        cmd.Parameters.Add("@VeterinarioId", SqlDbType.Int).Value = Db(m.VeterinarioId);
        cmd.Parameters.Add("@TipoCitaId", SqlDbType.Int).Value = Db(m.TipoCitaId);
        cmd.Parameters.Add("@FechaHora", SqlDbType.DateTime2).Value = Db(m.FechaHora);
        cmd.Parameters.Add("@Motivo", SqlDbType.NVarChar, 400).Value = Db(m.Motivo);
    }

    private static CitaItem Mapear(SqlDataReader rd)
    {
        var iMotivo = rd.GetOrdinal("Motivo");
        var iConsulta = rd.GetOrdinal("ConsultaId");

        return new CitaItem
        {
            CitaId = rd.GetInt32(rd.GetOrdinal("CitaId")),
            FechaHora = rd.GetDateTime(rd.GetOrdinal("FechaHora")),
            MascotaId = rd.GetInt32(rd.GetOrdinal("MascotaId")),
            Mascota = rd.GetString(rd.GetOrdinal("Mascota")),
            Cliente = rd.GetString(rd.GetOrdinal("Cliente")),
            Telefono = rd.GetString(rd.GetOrdinal("Telefono")),
            VeterinarioId = rd.GetInt32(rd.GetOrdinal("VeterinarioId")),
            Veterinario = rd.GetString(rd.GetOrdinal("Veterinario")),
            TipoCitaId = rd.GetInt32(rd.GetOrdinal("TipoCitaId")),
            Tipo = rd.GetString(rd.GetOrdinal("Tipo")),
            Estado = rd.GetString(rd.GetOrdinal("Estado")),
            Motivo = rd.IsDBNull(iMotivo) ? null : rd.GetString(iMotivo),
            ConsultaId = rd.IsDBNull(iConsulta) ? null : rd.GetInt32(iConsulta)
        };
    }
}
