namespace JEWA.Web.Models;

// Datos de la pantalla de listado de clientes: buscador + resultados
public class ClienteIndexViewModel
{
    public string? Texto { get; set; }
    public bool SoloActivos { get; set; } = true;
    public List<Cliente> Clientes { get; set; } = new();
}