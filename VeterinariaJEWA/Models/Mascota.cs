namespace JEWA.Web.Models;

/// <summary>Fila de usp_Mascota_Buscar / usp_Mascota_ObtenerPorId.</summary>
public class Mascota
{
    public int MascotaId { get; set; }
    public int ClienteId { get; set; }
    public string Cliente { get; set; } = "";
    public int RazaId { get; set; }
    public string Raza { get; set; } = "";
    public int EspecieId { get; set; }
    public string Especie { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string Sexo { get; set; } = "";
    public DateTime? FechaNacimiento { get; set; }
    public bool Activo { get; set; }

    public string SexoTexto => Sexo switch
    {
        "M" => "Macho",
        "H" => "Hembra",
        _ => ""
    };

    /// <summary>Edad en texto: "5 meses", "1 año", "3 años" o "Sin dato".</summary>
    public string Edad
    {
        get
        {
            if (FechaNacimiento is null) return "Sin dato";

            var hoy = DateTime.Today;
            var nacimiento = FechaNacimiento.Value.Date;
            var meses = (hoy.Year - nacimiento.Year) * 12 + hoy.Month - nacimiento.Month
                        - (hoy.Day < nacimiento.Day ? 1 : 0);
            if (meses < 0) meses = 0;

            if (meses < 12) return meses == 1 ? "1 mes" : $"{meses} meses";

            var anios = meses / 12;
            return anios == 1 ? "1 año" : $"{anios} años";
        }
    }
}

/// <summary>Datos de la pantalla de lista: filtros y resultado.</summary>
public class MascotaIndexViewModel
{
    public string? Texto { get; set; }
    public bool SoloActivos { get; set; } = true;
    public List<Mascota> Mascotas { get; set; } = new();
}

/// <summary>Datos del bloque "Mascotas" de la ficha del cliente.</summary>
public class MascotasDeClienteViewModel
{
    public int ClienteId { get; set; }
    public bool ClienteActivo { get; set; }
    public List<Mascota> Mascotas { get; set; } = new();
}
