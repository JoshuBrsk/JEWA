// Data/MedicamentoRepository.cs
using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

public class MedicamentoRepository
{
    private readonly ConexionDb _db;

    public MedicamentoRepository(ConexionDb db) => _db = db;

    public async Task<List<Medicamento>> BuscarAsync(string? texto, bool soloActivos, bool soloStockBajo)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "inventario.usp_Medicamento_Buscar");
        cmd.Parameters.Add("@Texto", SqlDbType.NVarChar, 200).Value = Db(texto);
        cmd.Parameters.Add("@SoloActivos", SqlDbType.Bit).Value = soloActivos;
        cmd.Parameters.Add("@SoloStockBajo", SqlDbType.Bit).Value = soloStockBajo;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<Medicamento>();
        while (await rd.ReadAsync())
            lista.Add(Mapear(rd));
        return lista;
    }

    /// El SP devuelve 2 conjuntos: el medicamento y sus últimos movimientos.
    public async Task<MedicamentoDetalleViewModel?> ObtenerPorIdAsync(int productoId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "inventario.usp_Medicamento_ObtenerPorId");
        cmd.Parameters.Add("@ProductoId", SqlDbType.Int).Value = productoId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        if (!await rd.ReadAsync())
            return null;

        var detalle = new MedicamentoDetalleViewModel { Medicamento = Mapear(rd) };

        await rd.NextResultAsync();
        while (await rd.ReadAsync())
        {
            var iMotivo = rd.GetOrdinal("Motivo");
            detalle.Movimientos.Add(new MovimientoItem
            {
                Fecha = rd.GetDateTime(rd.GetOrdinal("Fecha")),
                Tipo = rd.GetString(rd.GetOrdinal("Tipo")),
                Cantidad = rd.GetInt32(rd.GetOrdinal("Cantidad")),
                Motivo = rd.IsDBNull(iMotivo) ? null : rd.GetString(iMotivo)
            });
        }

        return detalle;
    }

    /// Devuelve el Id del medicamento creado.
    public async Task<int> CrearAsync(Medicamento m, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "inventario.usp_Medicamento_Crear");
        cmd.Parameters.Add("@StockInicial", SqlDbType.Int).Value = Db(m.StockInicial);
        AgregarDatos(cmd, m);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task ActualizarAsync(Medicamento m, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "inventario.usp_Medicamento_Actualizar");
        cmd.Parameters.Add("@ProductoId", SqlDbType.Int).Value = m.ProductoId;
        AgregarDatos(cmd, m);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task CambiarEstadoAsync(int productoId, bool activo, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "inventario.usp_Medicamento_CambiarEstado");
        cmd.Parameters.Add("@ProductoId", SqlDbType.Int).Value = productoId;
        cmd.Parameters.Add("@Activo", SqlDbType.Bit).Value = activo;
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task AjustarStockAsync(int productoId, string? tipo, int? cantidad, string? motivo,
                                        int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "inventario.usp_Medicamento_AjustarStock");
        cmd.Parameters.Add("@ProductoId", SqlDbType.Int).Value = productoId;
        cmd.Parameters.Add("@Tipo", SqlDbType.Char, 1).Value = Db(tipo);
        cmd.Parameters.Add("@Cantidad", SqlDbType.Int).Value = Db(cantidad);
        cmd.Parameters.Add("@Motivo", SqlDbType.NVarChar, 400).Value = Db(motivo);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // ---------------- Apoyo interno ----------------

    private static SqlCommand Procedimiento(SqlConnection cn, string nombre) =>
        new(nombre, cn) { CommandType = CommandType.StoredProcedure };

    private static object Db(object? valor) => valor ?? DBNull.Value;

    private static void AgregarDatos(SqlCommand cmd, Medicamento m)
    {
        cmd.Parameters.Add("@Nombre", SqlDbType.NVarChar, 200).Value = Db(m.Nombre);
        cmd.Parameters.Add("@StockMinimo", SqlDbType.Int).Value = Db(m.StockMinimo);

        var precio = cmd.Parameters.Add("@Precio", SqlDbType.Decimal);
        precio.Precision = 12;
        precio.Scale = 2;
        precio.Value = Db(m.Precio);
    }

    private static Medicamento Mapear(SqlDataReader rd) => new()
    {
        ProductoId = rd.GetInt32(rd.GetOrdinal("ProductoId")),
        Nombre = rd.GetString(rd.GetOrdinal("Nombre")),
        Stock = rd.GetInt32(rd.GetOrdinal("Stock")),
        StockMinimo = rd.GetInt32(rd.GetOrdinal("StockMinimo")),
        Precio = rd.GetDecimal(rd.GetOrdinal("Precio")),
        Activo = rd.GetBoolean(rd.GetOrdinal("Activo"))
    };
}
