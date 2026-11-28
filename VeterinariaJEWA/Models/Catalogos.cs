namespace JEWA.Web.Models;

public class Especie
{
    public int EspecieId { get; set; }
    public string Nombre { get; set; } = "";
}

public class Raza
{
    public int RazaId { get; set; }
    public int EspecieId { get; set; }
    public string Nombre { get; set; } = "";
}
