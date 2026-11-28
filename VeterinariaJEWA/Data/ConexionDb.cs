using Microsoft.Data.SqlClient;

namespace JEWA.Web.Data;

/// Entrega conexiones nuevas a SQL Server. Cada repositorio abre la suya con "using".
public class ConexionDb
{
    private readonly string _cadena;

    public ConexionDb(IConfiguration configuracion)
    {
        _cadena = configuracion.GetConnectionString("Default")
            ?? throw new InvalidOperationException(
                "Falta ConnectionStrings:Default en appsettings.json");
    }

    public SqlConnection Crear() => new SqlConnection(_cadena);
}
