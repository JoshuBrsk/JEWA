using System.ComponentModel.DataAnnotations;

namespace JEWA.Web.Models;

public class LoginViewModel
{
    [Required(ErrorMessage = "Escribe tu usuario.")]
    [StringLength(50, ErrorMessage = "El usuario no puede pasar de 50 caracteres.")]
    [Display(Name = "Usuario")]
    public string NombreUsuario { get; set; } = "";

    [Required(ErrorMessage = "Escribe tu contraseña.")]
    [DataType(DataType.Password)]
    [Display(Name = "Contraseña")]
    public string Contrasena { get; set; } = "";

    public string? ReturnUrl { get; set; }
}