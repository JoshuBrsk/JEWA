using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc.ModelBinding.Validation;
using Microsoft.AspNetCore.Mvc.Rendering;

namespace JEWA.Web.Models;

/// <summary>Campos comunes de crear y editar.</summary>
public abstract class MascotaBaseViewModel
{
    [Required(ErrorMessage = "Escribe el nombre de la mascota.")]
    [StringLength(50, MinimumLength = 2, ErrorMessage = "El nombre debe tener entre 2 y 50 caracteres.")]
    public string Nombre { get; set; } = "";

    [Required(ErrorMessage = "Selecciona el sexo.")]
    [RegularExpression("^[MH]$", ErrorMessage = "El sexo debe ser Macho o Hembra.")]
    public string Sexo { get; set; } = "";

    [Required(ErrorMessage = "Selecciona la raza.")]
    [Display(Name = "Raza")]
    public int? RazaId { get; set; }

    [DataType(DataType.Date)]
    [Display(Name = "Fecha de nacimiento")]
    public DateTime? FechaNacimiento { get; set; }

    // Se llena desde el controlador (agrupada por especie); no viene del formulario
    [ValidateNever]
    public List<SelectListItem> Razas { get; set; } = new();
}

public class MascotaCrearViewModel : MascotaBaseViewModel
{
    [Required(ErrorMessage = "Selecciona el dueño de la mascota.")]
    [Display(Name = "Dueño")]
    public int? ClienteId { get; set; }

    // true = el cliente viene de su ficha y no se puede cambiar
    public bool ClienteFijo { get; set; }

    [ValidateNever]
    public string ClienteNombre { get; set; } = "";

    [ValidateNever]
    public List<SelectListItem> Clientes { get; set; } = new();
}

public class MascotaEditarViewModel : MascotaBaseViewModel
{
    public int MascotaId { get; set; }

    // Solo se muestra: el dueño no se cambia al editar
    [ValidateNever]
    public string ClienteNombre { get; set; } = "";
}
