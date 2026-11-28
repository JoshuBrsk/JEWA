// Data/ConsultaRepository.cs
using System.Data;
using JEWA.Web.Models;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

public class ConsultaRepository
{
    private readonly ConexionDb _db;

    public ConsultaRepository(ConexionDb db) => _db = db;

    // =================================================================
    // CONSULTAS
    // =================================================================

    public async Task SincronizarVeterinariosAsync(int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Veterinario_Sincronizar");
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }
    public async Task<List<ConsultaResumen>> BuscarAsync(string? texto, DateTime? desde, DateTime? hasta, int? mascotaId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Consulta_Buscar");
        cmd.Parameters.Add("@Texto", SqlDbType.NVarChar, 200).Value = Db(texto);
        cmd.Parameters.Add("@Desde", SqlDbType.Date).Value = Db(desde?.Date);
        cmd.Parameters.Add("@Hasta", SqlDbType.Date).Value = Db(hasta?.Date);
        cmd.Parameters.Add("@MascotaId", SqlDbType.Int).Value = Db(mascotaId);
        cmd.Parameters.Add("@VeterinarioId", SqlDbType.Int).Value = DBNull.Value;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<ConsultaResumen>();
        while (await rd.ReadAsync())
        {
            lista.Add(new ConsultaResumen
            {
                ConsultaId = rd.GetInt32(rd.GetOrdinal("ConsultaId")),
                Fecha = rd.GetDateTime(rd.GetOrdinal("Fecha")),
                CitaId = EnteroONulo(rd, "CitaId"),
                MascotaId = rd.GetInt32(rd.GetOrdinal("MascotaId")),
                Mascota = rd.GetString(rd.GetOrdinal("Mascota")),
                ClienteId = rd.GetInt32(rd.GetOrdinal("ClienteId")),
                Cliente = rd.GetString(rd.GetOrdinal("Cliente")),
                VeterinarioId = rd.GetInt32(rd.GetOrdinal("VeterinarioId")),
                Veterinario = rd.GetString(rd.GetOrdinal("Veterinario")),
                Motivo = rd.GetString(rd.GetOrdinal("Motivo")),
                Diagnostico = TextoONulo(rd, "Diagnostico")
            });
        }
        return lista;
    }

    /// El SP devuelve 4 conjuntos: cabecera, diagnósticos, tratamientos y medicamentos.
    public async Task<ConsultaDetalle?> ObtenerPorIdAsync(int consultaId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Consulta_ObtenerPorId");
        cmd.Parameters.Add("@ConsultaId", SqlDbType.Int).Value = consultaId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        // 1. Cabecera
        if (!await rd.ReadAsync())
            return null;

        var consulta = new ConsultaDetalle
        {
            ConsultaId = rd.GetInt32(rd.GetOrdinal("ConsultaId")),
            CitaId = EnteroONulo(rd, "CitaId"),
            MascotaId = rd.GetInt32(rd.GetOrdinal("MascotaId")),
            Mascota = rd.GetString(rd.GetOrdinal("Mascota")),
            ClienteId = rd.GetInt32(rd.GetOrdinal("ClienteId")),
            Cliente = rd.GetString(rd.GetOrdinal("Cliente")),
            Especie = rd.GetString(rd.GetOrdinal("Especie")),
            Raza = rd.GetString(rd.GetOrdinal("Raza")),
            VeterinarioId = rd.GetInt32(rd.GetOrdinal("VeterinarioId")),
            Veterinario = rd.GetString(rd.GetOrdinal("Veterinario")),
            Fecha = rd.GetDateTime(rd.GetOrdinal("Fecha")),
            Motivo = rd.GetString(rd.GetOrdinal("Motivo")),
            Observaciones = TextoONulo(rd, "Observaciones"),
            PesoKg = DecimalONulo(rd, "PesoKg"),
            TemperaturaC = DecimalONulo(rd, "TemperaturaC"),
            FrecuenciaCardiaca = EnteroONulo(rd, "FrecuenciaCardiaca"),
            FrecuenciaRespiratoria = EnteroONulo(rd, "FrecuenciaRespiratoria")
        };

        // 2. Diagnósticos
        await rd.NextResultAsync();
        while (await rd.ReadAsync())
            consulta.Diagnosticos.Add(new DiagnosticoItem
            {
                DiagnosticoId = rd.GetInt32(rd.GetOrdinal("DiagnosticoId")),
                Descripcion = rd.GetString(rd.GetOrdinal("Descripcion"))
            });

        // 3. Tratamientos
        await rd.NextResultAsync();
        while (await rd.ReadAsync())
            consulta.Tratamientos.Add(new TratamientoItem
            {
                TratamientoId = rd.GetInt32(rd.GetOrdinal("TratamientoId")),
                Descripcion = rd.GetString(rd.GetOrdinal("Descripcion"))
            });

        // 4. Medicamentos de los tratamientos
        await rd.NextResultAsync();
        while (await rd.ReadAsync())
            consulta.Medicamentos.Add(new MedicamentoTratamientoItem
            {
                TratamientoId = rd.GetInt32(rd.GetOrdinal("TratamientoId")),
                ProductoId = rd.GetInt32(rd.GetOrdinal("ProductoId")),
                Producto = rd.GetString(rd.GetOrdinal("Producto")),
                Cantidad = rd.GetInt32(rd.GetOrdinal("Cantidad")),
                Dosis = rd.GetString(rd.GetOrdinal("Dosis")),
                Frecuencia = TextoONulo(rd, "Frecuencia")
            });

        return consulta;
    }

    /// Devuelve el Id de la consulta creada. Lanza SqlException (50001 a 50003) si no pasa las validaciones.
    public async Task<int> CrearAsync(ConsultaCrearViewModel m, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Consulta_Crear");
        cmd.Parameters.Add("@MascotaId", SqlDbType.Int).Value = m.MascotaId;
        cmd.Parameters.Add("@VeterinarioId", SqlDbType.Int).Value = Db(m.VeterinarioId);
        cmd.Parameters.Add("@Motivo", SqlDbType.NVarChar, 400).Value = Db(m.Motivo);
        cmd.Parameters.Add("@CitaId", SqlDbType.Int).Value = Db(m.CitaId);
        cmd.Parameters.Add("@Observaciones", SqlDbType.NVarChar, 1000).Value = Db(m.Observaciones);
        AgregarSignosVitales(cmd, m);
        cmd.Parameters.Add("@Diagnostico", SqlDbType.NVarChar, 1000).Value = Db(m.Diagnostico);
        cmd.Parameters.Add("@Tratamiento", SqlDbType.NVarChar, 1000).Value = Db(m.Tratamiento);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task ActualizarAsync(ConsultaEditarViewModel m, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Consulta_Actualizar");
        cmd.Parameters.Add("@ConsultaId", SqlDbType.Int).Value = m.ConsultaId;
        cmd.Parameters.Add("@Motivo", SqlDbType.NVarChar, 400).Value = Db(m.Motivo);
        cmd.Parameters.Add("@Observaciones", SqlDbType.NVarChar, 1000).Value = Db(m.Observaciones);
        AgregarSignosVitales(cmd, m);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // =================================================================
    // DIAGNÓSTICOS
    // =================================================================

    public async Task AgregarDiagnosticoAsync(int consultaId, string? descripcion, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Diagnostico_Agregar");
        cmd.Parameters.Add("@ConsultaId", SqlDbType.Int).Value = consultaId;
        cmd.Parameters.Add("@Descripcion", SqlDbType.NVarChar, 1000).Value = Db(descripcion);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task EliminarDiagnosticoAsync(int diagnosticoId, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Diagnostico_Eliminar");
        cmd.Parameters.Add("@DiagnosticoId", SqlDbType.Int).Value = diagnosticoId;
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // =================================================================
    // TRATAMIENTOS Y MEDICAMENTOS
    // =================================================================

    public async Task AgregarTratamientoAsync(int consultaId, string? descripcion, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Tratamiento_Agregar");
        cmd.Parameters.Add("@ConsultaId", SqlDbType.Int).Value = consultaId;
        cmd.Parameters.Add("@Descripcion", SqlDbType.NVarChar, 1000).Value = Db(descripcion);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    /// Falla (50001) si el tratamiento todavía tiene medicamentos.
    public async Task EliminarTratamientoAsync(int tratamientoId, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Tratamiento_Eliminar");
        cmd.Parameters.Add("@TratamientoId", SqlDbType.Int).Value = tratamientoId;
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    /// Descuenta el stock del inventario y registra la salida.
    public async Task AgregarMedicamentoAsync(int tratamientoId, int? productoId, int? cantidad,
                                              string? dosis, string? frecuencia, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Tratamiento_AgregarMedicamento");
        cmd.Parameters.Add("@TratamientoId", SqlDbType.Int).Value = tratamientoId;
        cmd.Parameters.Add("@ProductoId", SqlDbType.Int).Value = Db(productoId);
        cmd.Parameters.Add("@Cantidad", SqlDbType.Int).Value = Db(cantidad);
        cmd.Parameters.Add("@Dosis", SqlDbType.NVarChar, 200).Value = Db(dosis);
        cmd.Parameters.Add("@Frecuencia", SqlDbType.NVarChar, 200).Value = Db(frecuencia);
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    /// Devuelve el stock al inventario y registra la entrada.
    public async Task QuitarMedicamentoAsync(int tratamientoId, int productoId, int? usuarioEjecutorId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Tratamiento_QuitarMedicamento");
        cmd.Parameters.Add("@TratamientoId", SqlDbType.Int).Value = tratamientoId;
        cmd.Parameters.Add("@ProductoId", SqlDbType.Int).Value = productoId;
        cmd.Parameters.Add("@UsuarioEjecutorId", SqlDbType.Int).Value = Db(usuarioEjecutorId);

        await cn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // =================================================================
    // APOYO: mascotas, veterinarios y medicamentos para pantallas y desplegables
    // =================================================================

    /// Mascotas activas (primeras 100). Sin texto lista las primeras 100.
    public async Task<List<MascotaOpcion>> BuscarMascotasAsync(string? texto)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Mascota_Buscar");
        cmd.Parameters.Add("@Texto", SqlDbType.NVarChar, 200).Value = Db(texto);
        cmd.Parameters.Add("@SoloActivos", SqlDbType.Bit).Value = true;
        cmd.Parameters.Add("@ClienteId", SqlDbType.Int).Value = DBNull.Value;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<MascotaOpcion>();
        while (await rd.ReadAsync())
            lista.Add(MapearMascota(rd));
        return lista;
    }

    public async Task<MascotaOpcion?> ObtenerMascotaAsync(int mascotaId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Mascota_ObtenerPorId");
        cmd.Parameters.Add("@MascotaId", SqlDbType.Int).Value = mascotaId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();
        return await rd.ReadAsync() ? MapearMascota(rd) : null;
    }

    public async Task<List<PersonalOpcion>> ListarVeterinariosAsync()
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Personal_Listar");
        cmd.Parameters.Add("@Cargo", SqlDbType.NVarChar, 40).Value = "Veterinario";
        cmd.Parameters.Add("@SoloActivos", SqlDbType.Bit).Value = true;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<PersonalOpcion>();
        while (await rd.ReadAsync())
            lista.Add(MapearPersonal(rd));
        return lista;
    }

    /// Personal activo vinculado al usuario de la sesión (null si no hay vínculo).
    public async Task<PersonalOpcion?> ObtenerPersonalPorUsuarioAsync(int usuarioId)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "clinico.usp_Personal_ObtenerPorUsuario");
        cmd.Parameters.Add("@UsuarioId", SqlDbType.Int).Value = usuarioId;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();
        return await rd.ReadAsync() ? MapearPersonal(rd) : null;
    }

    public async Task<List<MedicamentoOpcion>> ListarMedicamentosAsync(bool soloConStock)
    {
        using var cn = _db.Crear();
        using var cmd = Procedimiento(cn, "inventario.usp_Medicamento_Listar");
        cmd.Parameters.Add("@SoloConStock", SqlDbType.Bit).Value = soloConStock;

        await cn.OpenAsync();
        using var rd = await cmd.ExecuteReaderAsync();

        var lista = new List<MedicamentoOpcion>();
        while (await rd.ReadAsync())
            lista.Add(new MedicamentoOpcion
            {
                ProductoId = rd.GetInt32(rd.GetOrdinal("ProductoId")),
                Nombre = rd.GetString(rd.GetOrdinal("Nombre")),
                Stock = rd.GetInt32(rd.GetOrdinal("Stock"))
            });
        return lista;
    }

    // =================================================================
    // Apoyo interno
    // =================================================================

    private static SqlCommand Procedimiento(SqlConnection cn, string nombre) =>
        new(nombre, cn) { CommandType = CommandType.StoredProcedure };

    private static object Db(object? valor) => valor ?? DBNull.Value;

    // Los tamaños son los de los PARÁMETROS de los SP (peso y temperatura: DECIMAL(9,2)).
    private static void AgregarSignosVitales(SqlCommand cmd, ConsultaDatosViewModel m)
    {
        AgregarDecimal(cmd, "@PesoKg", m.PesoKg);
        AgregarDecimal(cmd, "@TemperaturaC", m.TemperaturaC);
        cmd.Parameters.Add("@FrecuenciaCardiaca", SqlDbType.Int).Value = Db(m.FrecuenciaCardiaca);
        cmd.Parameters.Add("@FrecuenciaRespiratoria", SqlDbType.Int).Value = Db(m.FrecuenciaRespiratoria);
    }

    private static void AgregarDecimal(SqlCommand cmd, string nombre, decimal? valor)
    {
        var p = cmd.Parameters.Add(nombre, SqlDbType.Decimal);
        p.Precision = 9;
        p.Scale = 2;
        p.Value = Db(valor);
    }

    private static MascotaOpcion MapearMascota(SqlDataReader rd)
    {
        var iFecha = rd.GetOrdinal("FechaNacimiento");
        return new MascotaOpcion
        {
            MascotaId = rd.GetInt32(rd.GetOrdinal("MascotaId")),
            ClienteId = rd.GetInt32(rd.GetOrdinal("ClienteId")),
            Cliente = rd.GetString(rd.GetOrdinal("Cliente")),
            Nombre = rd.GetString(rd.GetOrdinal("Nombre")),
            Especie = rd.GetString(rd.GetOrdinal("Especie")),
            Raza = rd.GetString(rd.GetOrdinal("Raza")),
            Sexo = rd.GetString(rd.GetOrdinal("Sexo")),
            FechaNacimiento = rd.IsDBNull(iFecha) ? null : rd.GetDateTime(iFecha),
            Activo = rd.GetBoolean(rd.GetOrdinal("Activo"))
        };
    }

    private static PersonalOpcion MapearPersonal(SqlDataReader rd) => new()
    {
        PersonalId = rd.GetInt32(rd.GetOrdinal("PersonalId")),
        UsuarioId = EnteroONulo(rd, "UsuarioId"),
        Nombre = rd.GetString(rd.GetOrdinal("Nombre")),
        Apellido = rd.GetString(rd.GetOrdinal("Apellido")),
        Cargo = rd.GetString(rd.GetOrdinal("Cargo"))
    };

    private static string? TextoONulo(SqlDataReader rd, string columna)
    {
        var i = rd.GetOrdinal(columna);
        return rd.IsDBNull(i) ? null : rd.GetString(i);
    }

    private static int? EnteroONulo(SqlDataReader rd, string columna)
    {
        var i = rd.GetOrdinal(columna);
        return rd.IsDBNull(i) ? null : rd.GetInt32(i);
    }

    private static decimal? DecimalONulo(SqlDataReader rd, string columna)
    {
        var i = rd.GetOrdinal(columna);
        return rd.IsDBNull(i) ? null : rd.GetDecimal(i);
    }
}
