using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc.ModelBinding.Validation;
using Microsoft.AspNetCore.Mvc.Rendering;

namespace JEWA.Web.Models;

internal static class ReglasContrasena
{
    // Al menos una letra y un número. La longitud se valida con [StringLength].
    public const string Patron = @"^(?=.*[A-Za-z])(?=.*\d).+$";
    public const string MensajePatron = "Incluye al menos una letra y un número.";
    public const string MensajeLargo = "La contraseña debe tener entre 8 y 72 caracteres.";
}

public class IndexViewModel
{
    public string? Texto { get; set; }
    public bool SoloActivos { get; set; } = true;
    public List<Cliente> Clientes { get; set; } = new();
}

/// Campos comunes de crear y editar.
public abstract class UsuarioBaseViewModel
{
    [Required(ErrorMessage = "Escribe el correo.")]
    [EmailAddress(ErrorMessage = "El correo no es válido.")]
    [StringLength(100, ErrorMessage = "El correo no puede pasar de 100 caracteres.")]
    public string Correo { get; set; } = "";

    [Required(ErrorMessage = "Selecciona un rol.")]
    [Display(Name = "Rol")]
    public int? RolId { get; set; }

    // Se llena desde el controlador; no viene del formulario
    [ValidateNever]
    public List<SelectListItem> Roles { get; set; } = new();
}

public class UsuarioCrearViewModel : UsuarioBaseViewModel
{
    [Required(ErrorMessage = "Escribe el nombre de usuario.")]
    [RegularExpression(@"^[a-zA-Z0-9._-]{3,50}$",
        ErrorMessage = "Usa de 3 a 50 caracteres: letras, números, punto, guion o guion bajo, sin espacios.")]
    [Display(Name = "Usuario")]
    public string NombreUsuario { get; set; } = "";

    [Required(ErrorMessage = "Escribe una contraseña.")]
    [StringLength(72, MinimumLength = 8, ErrorMessage = ReglasContrasena.MensajeLargo)]
    [RegularExpression(ReglasContrasena.Patron, ErrorMessage = ReglasContrasena.MensajePatron)]
    [DataType(DataType.Password)]
    [Display(Name = "Contraseña")]
    public string Contrasena { get; set; } = "";

    [Required(ErrorMessage = "Repite la contraseña.")]
    [Compare(nameof(Contrasena), ErrorMessage = "Las contraseñas no coinciden.")]
    [DataType(DataType.Password)]
    [Display(Name = "Repetir contraseña")]
    public string ConfirmarContrasena { get; set; } = "";
}

public class UsuarioEditarViewModel : UsuarioBaseViewModel
{
    public int UsuarioId { get; set; }

    // Solo se muestra: el nombre de usuario no se puede cambiar
    [ValidateNever]
    [Display(Name = "Usuario")]
    public string NombreUsuario { get; set; } = "";
}

public class CambiarContrasenaViewModel
{
    public int UsuarioId { get; set; }

    [ValidateNever]
    [Display(Name = "Usuario")]
    public string NombreUsuario { get; set; } = "";

    [Required(ErrorMessage = "Escribe la nueva contraseña.")]
    [StringLength(72, MinimumLength = 8, ErrorMessage = ReglasContrasena.MensajeLargo)]
    [RegularExpression(ReglasContrasena.Patron, ErrorMessage = ReglasContrasena.MensajePatron)]
    [DataType(DataType.Password)]
    [Display(Name = "Nueva contraseña")]
    public string NuevaContrasena { get; set; } = "";

    [Required(ErrorMessage = "Repite la contraseña.")]
    [Compare(nameof(NuevaContrasena), ErrorMessage = "Las contraseñas no coinciden.")]
    [DataType(DataType.Password)]
    [Display(Name = "Repetir contraseña")]
    public string ConfirmarContrasena { get; set; } = "";
}

/// Datos de la pantalla de lista: filtros y resultado.
public class UsuarioIndexViewModel
{
    public string? Texto { get; set; }
    public bool SoloActivos { get; set; } = true;
    public List<Usuario> Usuarios { get; set; } = new();
}