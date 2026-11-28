using System.ComponentModel.DataAnnotations;

namespace JEWA.Web.Models;

public class Cliente
{
    public int ClienteId { get; set; }

    [Required(ErrorMessage = "Escribe el nombre.")]
    [StringLength(100, ErrorMessage = "El nombre no puede pasar de 100 caracteres.")]
    public string Nombre { get; set; } = "";

    [Required(ErrorMessage = "Escribe el apellido.")]
    [StringLength(100, ErrorMessage = "El apellido no puede pasar de 100 caracteres.")]
    public string Apellido { get; set; } = "";

    [Required(ErrorMessage = "Escribe el teléfono.")]
    [StringLength(20, ErrorMessage = "El teléfono no puede pasar de 20 caracteres.")]
    [RegularExpression(@"^[0-9+\- ]{7,20}$",
        ErrorMessage = "Usa al menos 7 dígitos; solo se permiten números, espacios, + y -.")]
    [Display(Name = "Teléfono")]
    public string Telefono { get; set; } = "";

    [EmailAddress(ErrorMessage = "El correo no es válido.")]
    [StringLength(100, ErrorMessage = "El correo no puede pasar de 100 caracteres.")]
    public string? Correo { get; set; }

    [StringLength(200, ErrorMessage = "La dirección no puede pasar de 200 caracteres.")]
    [Display(Name = "Dirección")]
    public string? Direccion { get; set; }

    public bool Activo { get; set; } = true;

    public string NombreCompleto => $"{Nombre} {Apellido}";
}